// Nyomtatható PDF-jelentés egy lapról vagy egy egész edzésről.
//
// A felépítés tiszta Dart (nincs benne képernyő- vagy platformfüggés), így
// tesztből is előállítható: a képeket (jelölt, kivágott lapfotó) és a
// betűtípusokat kívülről kapja.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../data/models.dart';
import '../data/stats.dart';
import '../engine/target.dart';
import '../ui/widgets.dart' show fmtDate, fmtNum, fmtShortDate, fmtTime;

/// A jelentés betűtípusai: Noto Sans a szövegnek, Space Grotesk a számoknak
/// és címeknek (ugyanaz, mint az appban).
class ReportFonts {
  final pw.Font body, bold, display;
  const ReportFonts({required this.body, required this.bold, required this.display});
}

/// Egy lap adatai a jelentéshez: a lap és a jelölt, a céltáblára vágott fotó.
class SheetReportItem {
  final Sheet sheet;
  final Uint8List? markedImage; // JPEG vagy PNG; null = nincs fotó
  final String title;
  const SheetReportItem(this.sheet, this.markedImage, this.title);
}

// Nyomtatásbarát paletta: fehér papír, az app tintaszíne és narancs kiemelése.
const _ink = PdfColor.fromInt(0xFF16110B);
const _muted = PdfColor.fromInt(0xFF6B6157);
const _rule = PdfColor.fromInt(0xFFD9D1C3);
const _paper = PdfColor.fromInt(0xFFF7F3E8);
const _track = PdfColor.fromInt(0xFFEDE6D6);
const _orange = PdfColor.fromInt(0xFFEA7D54);
const _orangeText = PdfColor.fromInt(0xFFB4532E);
const _coral = PdfColor.fromInt(0xFFF05462);
const _yellow = PdfColor.fromInt(0xFFF6BE67);
const _yellowTint = PdfColor.fromInt(0xFFFCEBC7);
const _aim = PdfColor.fromInt(0xFF1F8F7A);
const _blackDisc = PdfColor.fromInt(0xFF2B2B2B);
const _whiteDisc = PdfColor.fromInt(0xFFF6EFD5);

/// A lövedék felirata (pl. „.22 LR”).
String caliberLabel(double mm) {
  for (final (d, label) in AppSettings.calibers) {
    if ((mm - d).abs() < 0.05) return label;
  }
  return '${fmtNum(mm, 1)} mm';
}

class ReportBuilder {
  ReportBuilder(this.fonts, {DateTime? generatedAt}) : generatedAt = generatedAt ?? DateTime.now();
  final ReportFonts fonts;
  final DateTime generatedAt;

  late final pw.ThemeData _theme = pw.ThemeData.withFont(base: fonts.body, bold: fonts.bold).copyWith(
    defaultTextStyle: pw.TextStyle(font: fonts.body, fontBold: fonts.bold, fontSize: 9.5, color: _ink),
  );

  pw.TextStyle _display(double size, {PdfColor color = _ink}) =>
      pw.TextStyle(font: fonts.display, fontSize: size, color: color, lineSpacing: 0);
  pw.TextStyle get _small => const pw.TextStyle(fontSize: 8, color: _muted);
  pw.TextStyle get _kicker =>
      pw.TextStyle(font: fonts.display, fontSize: 8, color: _orangeText, letterSpacing: 1.4);

  // ---------------------------------------------------------------- dokumentum

  /// Egy lap jelentése (egy A4-es oldal).
  Future<Uint8List> sheetReport(SheetReportItem item) async {
    final doc = pw.Document(title: 'Lőlap – ${item.title}', author: 'Bullseye', creator: 'Bullseye lőlap-kiértékelő');
    _addSheetPage(doc, item, kicker: 'LŐLAP-JELENTÉS');
    return doc.save();
  }

  /// Edzés jelentése: összesítő oldal, utána laponként egy-egy oldal.
  Future<Uint8List> sessionReport(Session session, List<SheetReportItem> items) async {
    final title = session.title.isNotEmpty ? session.title : fmtDate(session.date);
    final doc = pw.Document(title: 'Edzés – $title', author: 'Bullseye', creator: 'Bullseye lőlap-kiértékelő');
    doc.addPage(_page((_) => _sessionSummary(session, items, title)));
    for (var i = 0; i < items.length; i++) {
      _addSheetPage(doc, items[i], kicker: '${i + 1}. LAP / ${items.length}');
    }
    return doc.save();
  }

  pw.MultiPage _page(List<pw.Widget> Function(pw.Context) build) => pw.MultiPage(
    pageTheme: pw.PageTheme(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(36, 34, 36, 28),
      theme: _theme,
    ),
    footer: _footer,
    build: build,
  );

  pw.Widget _footer(pw.Context ctx) => pw.Container(
    margin: const pw.EdgeInsets.only(top: 12),
    padding: const pw.EdgeInsets.only(top: 6),
    decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: _rule, width: 0.6))),
    child: pw.Row(children: [
      pw.Text('BULLSEYE', style: _display(7.5, color: _ink).copyWith(letterSpacing: 1.4)),
      pw.SizedBox(width: 6),
      pw.Text('lőlap-kiértékelő', style: _small),
      pw.Spacer(),
      pw.Text('Készült: ${fmtShortDate(generatedAt)} ${fmtTime(generatedAt)}', style: _small),
      pw.SizedBox(width: 14),
      pw.Text('${ctx.pageNumber} / ${ctx.pagesCount}', style: _small),
    ]),
  );

  void _addSheetPage(pw.Document doc, SheetReportItem item, {required String kicker}) {
    doc.addPage(_page((_) => _sheetContent(item, kicker)));
  }

  // ---------------------------------------------------------------- egy lap

  List<pw.Widget> _sheetContent(SheetReportItem item, String kicker) {
    final sheet = item.sheet;
    final views = sheet.views();
    final total = views.fold<int>(0, (a, v) => a + v.score);
    final sorted = [...views]..sort((a, b) => b.score.compareTo(a.score));
    final checks = views.where((v) => v.needsCheck).toList();
    final group = groupStats(shotOffsets(sheet));
    final spec = sheet.spec;
    final meta = [
      '${fmtDate(sheet.createdAt)}, ${fmtTime(sheet.createdAt)}',
      if (sheet.shooter.trim().isNotEmpty) 'Lövő: ${sheet.shooter.trim()}',
      spec.name,
      caliberLabel(spec.pelletDiameterMm),
    ].join('  ·  ');
    return [
      _header(kicker: kicker, title: item.title, meta: meta, score: '$total', scoreSub: '${views.length} lövés'),
      pw.SizedBox(height: 12),
      _kpis([
        ('Lövések', '${views.length}', 'megadott: ${sheet.expectedShots}'),
        ('Átlag', views.isEmpty ? '–' : fmtNum(total / views.length, 2), 'pont / lövés'),
        ('Legjobb', sorted.isEmpty ? '–' : '${sorted.first.score}', sorted.isEmpty ? '' : '${sorted.first.index}. lövés'),
        ('Leggyengébb', sorted.isEmpty ? '–' : '${sorted.last.score}', sorted.isEmpty ? '' : '${sorted.last.index}. lövés'),
        ('Ellenőrizendő', '${checks.length}', checks.isEmpty ? 'nincs határeset' : 'nézőkével'),
      ]),
      ..._notices(sheet),
      pw.SizedBox(height: 14),
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.SizedBox(
          width: 300,
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            _targetImage(item.markedImage, 300),
            pw.SizedBox(height: 6),
            _markerLegend(),
          ]),
        ),
        pw.SizedBox(width: 18),
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            _sectionTitle('Lövések gyűrűnként'),
            _ringBars(views.map((v) => v.score), spec),
            if (checks.isNotEmpty) ...[
              pw.SizedBox(height: 14),
              _checkList(checks),
            ],
          ]),
        ),
      ]),
      pw.SizedBox(height: 14),
      _groupSection(group, [shotOffsets(sheet)], spec),
      pw.SizedBox(height: 14),
      _sectionTitle('Lövések'),
      _shotGrid(views),
    ];
  }

  List<pw.Widget> _notices(Sheet sheet) {
    final n = sheet.shots.length;
    final out = <String>[
      if (n != sheet.expectedShots)
        'A lapon $n lövés van, a megadott lövésszám ${sheet.expectedShots}. '
            'Ha ez nem stimmel, pótold vagy töröld a lövést az appban.',
      if (sheet.irregular) 'Nem szabályos lap: szabályosan ${sheet.regulationShots} lövés van egy lapon.',
      if (sheet.geometry == null) 'A céltábla gyűrűit nem sikerült felismerni, a pontok kézi értékek.',
    ];
    return [
      for (final t in out) ...[
        pw.SizedBox(height: 8),
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: pw.BoxDecoration(
            color: _yellowTint,
            borderRadius: pw.BorderRadius.circular(4),
            border: pw.Border.all(color: _yellow, width: 0.8),
          ),
          child: pw.Text(t, style: const pw.TextStyle(fontSize: 8.5)),
        ),
      ],
    ];
  }

  // ---------------------------------------------------------------- edzés

  List<pw.Widget> _sessionSummary(Session session, List<SheetReportItem> items, String title) {
    final sheets = [for (final i in items) i.sheet];
    final allViews = [for (final s in sheets) ...s.views()];
    final total = allViews.fold<int>(0, (a, v) => a + v.score);
    final shots = allViews.length;
    final best = sheets.isEmpty ? null : sheets.reduce((a, b) => b.total > a.total ? b : a);
    final bestIdx = best == null ? 0 : sheets.indexOf(best) + 1;
    final checks = allViews.where((v) => v.needsCheck).length;
    final offsets = [for (final s in sheets) shotOffsets(s)];
    final group = groupStats([for (final o in offsets) ...o]);
    final rank = shooterRanking(sheets);
    final shooters = {for (final s in sheets) if (s.shooter.trim().isNotEmpty) s.shooter.trim()};
    final spec = sheets.isEmpty ? TargetSpec.mdlszGyorspont : sheets.first.spec;
    final calibers = {for (final s in sheets) caliberLabel(s.spec.pelletDiameterMm)};
    final meta = [
      fmtDate(session.date),
      '${sheets.length} lap',
      if (shooters.length == 1) 'Lövő: ${shooters.first}',
      if (shooters.length > 1) '${shooters.length} lövő',
      calibers.join(', '),
    ].join('  ·  ');
    final maxTotal = sheets.isEmpty ? 1 : sheets.map((s) => s.total).reduce(math.max).clamp(1, 1 << 30);
    return [
      _header(kicker: 'EDZÉSJELENTÉS', title: title, meta: meta, score: '$total', scoreSub: '$shots lövés'),
      pw.SizedBox(height: 12),
      _kpis([
        ('Lapok', '${sheets.length}', '$shots lövés'),
        ('Átlag / lap', sheets.isEmpty ? '–' : fmtNum(total / sheets.length), 'pont'),
        ('Átlag / lövés', shots == 0 ? '–' : fmtNum(total / shots, 2), 'pont'),
        ('Legjobb lap', best == null ? '–' : '${best.total}', best == null ? '' : sheetTitle(best, bestIdx)),
        ('Ellenőrizendő', '$checks', checks == 0 ? 'nincs határeset' : 'lövés, nézőkével'),
      ]),
      pw.SizedBox(height: 16),
      _sectionTitle('Lapok'),
      pw.Table(
        columnWidths: const {
          0: pw.FixedColumnWidth(22),
          1: pw.FlexColumnWidth(2.2),
          2: pw.FlexColumnWidth(1.6),
          3: pw.FixedColumnWidth(36),
          4: pw.FixedColumnWidth(34),
          5: pw.FlexColumnWidth(2),
          6: pw.FixedColumnWidth(34),
        },
        defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
        border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: _rule, width: 0.5)),
        children: [
          _headRow(['#', 'Lap', 'Lövő', 'Idő', 'Lövés', '', 'Pont'], rightFrom: 3),
          for (var i = 0; i < sheets.length; i++)
            pw.TableRow(children: [
              _cell('${i + 1}.', style: _small),
              _cell(items[i].title),
              _cell(sheets[i].shooter.trim().isEmpty ? '–' : sheets[i].shooter.trim()),
              _cell(fmtTime(sheets[i].createdAt), right: true),
              _cell('${sheets[i].shots.length}', right: true),
              pw.Padding(
                padding: const pw.EdgeInsets.only(left: 10, right: 4),
                child: _bar(sheets[i].total / maxTotal, highlight: sheets[i] == best),
              ),
              _cell('${sheets[i].total}', right: true, style: _display(11)),
            ]),
        ],
      ),
      pw.SizedBox(height: 16),
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            _sectionTitle('Lövések gyűrűnként (összesen)'),
            _ringBars(allViews.map((v) => v.score), spec),
          ]),
        ),
        if (rank.length >= 2) ...[
          pw.SizedBox(width: 18),
          pw.Expanded(
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              _sectionTitle('Rangsor'),
              pw.Table(
                columnWidths: const {
                  0: pw.FixedColumnWidth(22),
                  1: pw.FlexColumnWidth(),
                  2: pw.FixedColumnWidth(28),
                  3: pw.FixedColumnWidth(40),
                  4: pw.FixedColumnWidth(44),
                },
                border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: _rule, width: 0.5)),
                children: [
                  _headRow(['', 'Lövő', 'Lap', 'Legjobb', 'Összesen'], rightFrom: 2),
                  for (var i = 0; i < rank.length; i++)
                    pw.TableRow(children: [
                      _cell('${i + 1}.', style: _small),
                      _cell(rank[i].name),
                      _cell('${rank[i].sheets}', right: true),
                      _cell('${rank[i].best}', right: true),
                      _cell('${rank[i].total}', right: true, style: _display(11)),
                    ]),
                ],
              ),
            ]),
          ),
        ],
      ]),
      pw.SizedBox(height: 16),
      _groupSection(group, offsets, spec, combined: true),
    ];
  }

  // ---------------------------------------------------------------- építőelemek

  pw.Widget _header({
    required String kicker,
    required String title,
    required String meta,
    required String score,
    required String scoreSub,
  }) =>
      pw.Container(
        padding: const pw.EdgeInsets.only(bottom: 10),
        decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _ink, width: 1.2))),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          pw.Expanded(
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text(kicker, style: _kicker),
              pw.SizedBox(height: 3),
              pw.Text(title, style: _display(20), maxLines: 2),
              pw.SizedBox(height: 4),
              pw.Text(meta, style: const pw.TextStyle(fontSize: 8.5, color: _muted)),
            ]),
          ),
          pw.SizedBox(width: 16),
          pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
            pw.Text(score, style: _display(40)),
            pw.Text('pont  ·  $scoreSub', style: const pw.TextStyle(fontSize: 8.5, color: _muted)),
          ]),
        ]),
      );

  pw.Widget _kpis(List<(String, String, String)> cells) => pw.Row(children: [
    for (var i = 0; i < cells.length; i++) ...[
      if (i > 0) pw.SizedBox(width: 6),
      pw.Expanded(
        child: pw.Container(
          padding: const pw.EdgeInsets.fromLTRB(9, 7, 9, 7),
          decoration: pw.BoxDecoration(color: _paper, borderRadius: pw.BorderRadius.circular(5)),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(cells[i].$1.toUpperCase(), style: _display(6.5, color: _muted).copyWith(letterSpacing: 0.8)),
            pw.SizedBox(height: 3),
            pw.Text(cells[i].$2, style: _display(15)),
            pw.SizedBox(height: 1),
            pw.Text(cells[i].$3, style: const pw.TextStyle(fontSize: 7.5, color: _muted), maxLines: 1),
          ]),
        ),
      ),
    ],
  ]);

  pw.Widget _sectionTitle(String t) => pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 6),
    child: pw.Text(t.toUpperCase(), style: _display(8.5).copyWith(letterSpacing: 1)),
  );

  pw.Widget _targetImage(Uint8List? bytes, double side) {
    if (bytes == null) {
      return pw.Container(
        width: side,
        height: side,
        alignment: pw.Alignment.center,
        decoration: pw.BoxDecoration(color: _paper, borderRadius: pw.BorderRadius.circular(6)),
        child: pw.Text('A lap fotója nem érhető el.', style: _small),
      );
    }
    return pw.ClipRRect(
      horizontalRadius: 6,
      verticalRadius: 6,
      child: pw.Image(pw.MemoryImage(bytes), width: side, height: side, fit: pw.BoxFit.cover),
    );
  }

  pw.Widget _markerLegend() {
    pw.Widget item(PdfColor c, String label, {bool dashed = false}) => pw.Row(mainAxisSize: pw.MainAxisSize.min, children: [
      pw.Container(
        width: 9,
        height: 9,
        decoration: pw.BoxDecoration(
          shape: pw.BoxShape.circle,
          border: pw.Border.all(color: c, width: 2, style: dashed ? pw.BorderStyle.dashed : pw.BorderStyle.solid),
        ),
      ),
      pw.SizedBox(width: 4),
      pw.Text(label, style: _small),
    ]);
    return pw.Wrap(spacing: 12, runSpacing: 4, children: [
      item(_coral, 'Találat (sorszám: pont)'),
      item(_yellow, 'Ellenőrizendő (?)', dashed: true),
      item(const PdfColor.fromInt(0xFFB8AE95), 'Kézzel javított'),
    ]);
  }

  /// Gyűrűnkénti darabszám vízszintes sávokkal, a legmagasabb értéktől lefelé.
  pw.Widget _ringBars(Iterable<int> scores, TargetSpec spec) {
    final counts = <int, int>{};
    for (final s in scores) {
      counts[s] = (counts[s] ?? 0) + 1;
    }
    if (counts.isEmpty) return pw.Text('Nincs lövés.', style: _small);
    final lowest = math.min(counts.keys.reduce(math.min), spec.ringCount - 6);
    final maxCount = counts.values.reduce(math.max);
    final rows = [for (var k = spec.ringCount; k >= math.max(lowest, 0); k--) k];
    return pw.Column(children: [
      for (final k in rows)
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 1.6),
          child: pw.Row(children: [
            pw.SizedBox(
              width: 20,
              child: pw.Text(k == 0 ? '0' : '$k',
                  style: _display(9, color: (counts[k] ?? 0) == 0 ? _muted : _ink), textAlign: pw.TextAlign.right),
            ),
            pw.SizedBox(width: 8),
            pw.Expanded(child: _bar((counts[k] ?? 0) / maxCount, height: 9)),
            pw.SizedBox(
              width: 26,
              child: pw.Text((counts[k] ?? 0) == 0 ? '–' : '${counts[k]}×',
                  style: pw.TextStyle(fontSize: 8.5, color: (counts[k] ?? 0) == 0 ? _muted : _ink),
                  textAlign: pw.TextAlign.right),
            ),
          ]),
        ),
    ]);
  }

  pw.Widget _bar(double frac, {double height = 7, bool highlight = true}) {
    final f = (frac.clamp(0.0, 1.0) * 1000).round();
    return pw.ClipRRect(
      horizontalRadius: height / 2,
      verticalRadius: height / 2,
      child: pw.Container(
        height: height,
        color: _track,
        child: pw.Row(children: [
          if (f > 0) pw.Expanded(flex: f, child: pw.Container(color: highlight ? _orange : _muted)),
          if (f < 1000) pw.Expanded(flex: 1000 - f, child: pw.SizedBox()),
        ]),
      ),
    );
  }

  pw.TableRow _headRow(List<String> cells, {int rightFrom = 99}) => pw.TableRow(
    decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _ink, width: 0.8))),
    children: [
      for (var i = 0; i < cells.length; i++)
        _cell(cells[i].toUpperCase(), right: i >= rightFrom, style: _display(6.5, color: _muted).copyWith(letterSpacing: 0.8)),
    ],
  );

  pw.Widget _cell(String t, {bool right = false, pw.TextStyle? style}) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 3),
    child: pw.Text(t, style: style, textAlign: right ? pw.TextAlign.right : pw.TextAlign.left, maxLines: 1),
  );

  /// Szórásminta: rajz a lövésekről a céltábla középpontjához képest, irány,
  /// szórás és a csoportközép eltolódása MOA-ban 15 és 25 méterre.
  pw.Widget _groupSection(GroupStats? group, List<List<(double, double)>> offsets, TargetSpec spec,
      {bool combined = false}) {
    final points = [for (final o in offsets) ...o];
    final ok = group != null && group.n >= 3;
    return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      _sectionTitle(combined ? 'Szórásminta (minden lap)' : 'Szórásminta'),
      pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Container(
          width: 150,
          height: 150,
          decoration: pw.BoxDecoration(color: _paper, borderRadius: pw.BorderRadius.circular(6)),
          child: pw.CustomPaint(
            size: const PdfPoint(150, 150),
            painter: (canvas, size) => _paintGroup(canvas, size, points, ok ? group : null, spec),
          ),
        ),
        pw.SizedBox(width: 18),
        pw.Expanded(
          child: !ok
              ? pw.Text('Legalább 3 lövés kell a szórásminta elemzéséhez.', style: _small)
              : pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  pw.Text(group.describe(), style: _display(12)),
                  pw.SizedBox(height: 6),
                  pw.Row(children: [
                    _miniStat('Csoportközép eltolódása', '${fmtNum(group.offset, 0)} mm'),
                    _miniStat('Átlagos szórás', '${fmtNum(group.spread, 0)} mm'),
                    _miniStat('Csoportméret', '${fmtNum(group.maxSpread, 0)} mm'),
                  ]),
                  pw.SizedBox(height: 8),
                  _moaTable(group),
                  pw.SizedBox(height: 6),
                  if (group.hasAim)
                    pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                      pw.Container(
                        width: 8,
                        height: 8,
                        margin: const pw.EdgeInsets.only(top: 2, right: 6),
                        decoration: pw.BoxDecoration(
                            shape: pw.BoxShape.circle, border: pw.Border.all(color: _aim, width: 1.6)),
                      ),
                      pw.Expanded(child: pw.Text(group.aimText(spec), style: const pw.TextStyle(fontSize: 8.5))),
                    ])
                  else
                    pw.Text(group.aimText(spec), style: const pw.TextStyle(fontSize: 8.5)),
                ]),
        ),
      ]),
    ]);
  }

  pw.Widget _miniStat(String label, String value) => pw.Expanded(
    child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Text(label, style: const pw.TextStyle(fontSize: 7.5, color: _muted)),
      pw.Text(value, style: _display(11)),
    ]),
  );

  pw.Widget _moaTable(GroupStats g) {
    String f(double v) => fmtNum(v, 1);
    return pw.Table(
      columnWidths: const {
        0: pw.FixedColumnWidth(34),
        1: pw.FlexColumnWidth(1.1),
        2: pw.FlexColumnWidth(1.3),
        3: pw.FlexColumnWidth(1.1),
        4: pw.FlexColumnWidth(1.2),
      },
      border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: _rule, width: 0.5)),
      children: [
        _headRow(['Táv', 'Eltolódás', 'Vízszintes', 'Függőleges', 'Csoportméret'], rightFrom: 1),
        for (final m in g.moaOffsets)
          pw.TableRow(children: [
            _cell('${m.distM} m', style: _display(9)),
            _cell('${f(m.total)} MOA', right: true, style: pw.TextStyle(font: fonts.bold, fontSize: 9)),
            _cell(m.horizontalText == '0' ? '0' : '${m.horizontalText.split(' ').first} MOA ${m.horizontalText.split(' ').last}',
                right: true),
            _cell(m.verticalText == '0' ? '0' : '${m.verticalText.split(' ').first} MOA ${m.verticalText.split(' ').last}',
                right: true),
            _cell('${f(g.groupMoa(m.distM))} MOA', right: true),
          ]),
      ],
    );
  }

  void _paintGroup(PdfGraphics c, PdfPoint size, List<(double, double)> pts, GroupStats? g, TargetSpec spec) {
    final cx = size.x / 2, cy = size.y / 2;
    var maxMm = spec.blackRadius * spec.ringSpacingMm;
    for (final p in pts) {
      maxMm = math.max(maxMm, math.sqrt(p.$1 * p.$1 + p.$2 * p.$2) + 5);
    }
    maxMm = math.min(maxMm, spec.ringRadius(1) * spec.ringSpacingMm);
    final k = (size.x / 2 - 6) / maxMm;
    // PDF-ben az y tengely felfelé mutat, ahogy a mm-eltolásoknál is.
    double px(double x) => cx + x * k;
    double py(double y) => cy + y * k;
    void disc(double x, double y, double r, PdfColor col) {
      c
        ..setFillColor(col)
        ..drawEllipse(x, y, r, r)
        ..fillPath();
    }

    void ring(double x, double y, double r, PdfColor col, double w) {
      c
        ..setStrokeColor(col)
        ..setLineWidth(w)
        ..drawEllipse(x, y, r, r)
        ..strokePath();
    }

    disc(cx, cy, spec.blackRadius * spec.ringSpacingMm * k, _blackDisc);
    disc(cx, cy, spec.whiteDiskRadius * spec.ringSpacingMm * k, _whiteDisc);
    for (var r = 1; r <= spec.ringCount; r++) {
      final rr = spec.ringRadius(r) * spec.ringSpacingMm * k;
      if (rr > size.x / 2 - 2) continue;
      final inBlack = r > spec.blackOuterRing && r <= spec.blackInnerRing;
      ring(cx, cy, rr, inBlack ? const PdfColor(1, 1, 1, 0.55) : const PdfColor(0, 0, 0, 0.35), 0.5);
    }
    final rp = math.max(spec.pelletDiameterMm / 2 * k, 1.8);
    for (final p in pts) {
      disc(px(p.$1), py(p.$2), rp + 0.6, _ink);
      disc(px(p.$1), py(p.$2), rp, _coral);
    }
    if (g == null) return;
    final gx = px(g.meanX), gy = py(g.meanY);
    ring(gx, gy, g.spread * k, _ink, 2.6);
    ring(gx, gy, g.spread * k, _yellow, 1.4);
    for (final (w, col) in [(2.6, _ink), (1.4, _yellow)]) {
      c
        ..setStrokeColor(col)
        ..setLineWidth(w)
        ..moveTo(gx - 5, gy)
        ..lineTo(gx + 5, gy)
        ..moveTo(gx, gy - 5)
        ..lineTo(gx, gy + 5)
        ..strokePath();
    }
    if (g.hasAim) {
      final ax = px(g.aimX), ay = py(g.aimY);
      for (final (w, col) in [(2.8, PdfColors.white), (1.4, _aim)]) {
        c
          ..setStrokeColor(col)
          ..setLineWidth(w)
          ..drawEllipse(ax, ay, 4, 4)
          ..moveTo(ax - 8, ay)
          ..lineTo(ax - 4, ay)
          ..moveTo(ax + 4, ay)
          ..lineTo(ax + 8, ay)
          ..moveTo(ax, ay - 8)
          ..lineTo(ax, ay - 4)
          ..moveTo(ax, ay + 4)
          ..lineTo(ax, ay + 8)
          ..strokePath();
      }
    }
  }

  /// Lövések sorszámmal és ponttal, soronként 15.
  pw.Widget _shotGrid(List<ShotView> views) {
    if (views.isEmpty) return pw.Text('Nincs lövés a lapon.', style: _small);
    const per = 15;
    final rows = <pw.TableRow>[];
    for (var i = 0; i < views.length; i += per) {
      final chunk = views.sublist(i, math.min(i + per, views.length));
      final pad = per - chunk.length;
      rows
        ..add(pw.TableRow(children: [
          _gridCell('Lövés', head: true),
          for (final v in chunk) _gridCell('${v.index}', small: true),
          for (var p = 0; p < pad; p++) pw.SizedBox(),
        ]))
        ..add(pw.TableRow(children: [
          _gridCell('Pont', head: true),
          for (final v in chunk)
            _gridCell('${v.score}${v.needsCheck ? '?' : ''}${v.overridden || !v.shot.auto ? '*' : ''}',
                fill: v.needsCheck ? _yellowTint : null, strong: true),
          for (var p = 0; p < pad; p++) pw.SizedBox(),
        ]));
    }
    final edited = views.any((v) => v.overridden || !v.shot.auto);
    return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Table(
        columnWidths: {0: const pw.FixedColumnWidth(40), for (var i = 1; i <= per; i++) i: const pw.FlexColumnWidth()},
        border: pw.TableBorder.all(color: _rule, width: 0.5),
        children: rows,
      ),
      pw.SizedBox(height: 4),
      pw.Text(
        [
          '? = nézőkével ellenőrizendő',
          if (edited) '* = kézzel javított vagy hozzáadott',
          'Vonalérintésnél a magasabb érték számít.',
        ].join('   ·   '),
        style: _small,
      ),
    ]);
  }

  pw.Widget _gridCell(String t, {bool head = false, bool small = false, bool strong = false, PdfColor? fill}) =>
      pw.Container(
        color: fill ?? (head ? _paper : null),
        padding: const pw.EdgeInsets.symmetric(vertical: 3.5, horizontal: 2),
        alignment: head ? pw.Alignment.centerLeft : pw.Alignment.center,
        child: pw.Text(
          t,
          style: head
              ? _display(6.5, color: _muted).copyWith(letterSpacing: 0.6)
              : strong
                  ? _display(10.5)
                  : const pw.TextStyle(fontSize: 7.5, color: _muted),
        ),
      );

  pw.Widget _checkList(List<ShotView> checks) => pw.Container(
    width: double.infinity,
    padding: const pw.EdgeInsets.fromLTRB(10, 8, 10, 8),
    decoration: pw.BoxDecoration(
      color: _yellowTint,
      borderRadius: pw.BorderRadius.circular(5),
    ),
    child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Text('NÉZŐKÉVEL ELLENŐRIZENDŐ', style: _display(7.5).copyWith(letterSpacing: 1)),
      pw.SizedBox(height: 4),
      for (final c in checks)
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 1.5),
          child: pw.RichText(
            text: pw.TextSpan(style: const pw.TextStyle(fontSize: 8), children: [
              pw.TextSpan(text: '${c.index}. – ${c.score} p', style: pw.TextStyle(font: fonts.bold)),
              if (c.note.isNotEmpty) pw.TextSpan(text: ': ${c.note}'),
            ]),
          ),
        ),
    ]),
  );
}
