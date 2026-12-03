// A jelentés előnézete: a kész PDF oldalai, alatta a megosztás, a nyomtatás
// és (lapnál) az eredménykártya képként való megosztása.
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

import '../data/models.dart';
import '../data/store.dart';
import '../platform.dart';
import '../services/export.dart';
import 'theme.dart';
import 'widgets.dart';

class ReportScreen extends StatefulWidget {
  const ReportScreen({
    super.key,
    required this.title,
    required this.subtitle,
    required this.buildPdf,
    required this.fileName,
    required this.shareText,
    this.buildImage,
  });

  /// Egy lap jelentése.
  factory ReportScreen.sheet(AppStore store, Sheet sheet) {
    final name = 'lolap_${fileStamp(sheet.createdAt)}';
    return ReportScreen(
      title: 'Lőlap-jelentés',
      subtitle: sheet.name.trim().isNotEmpty ? sheet.name.trim() : '${fmtShortDate(sheet.createdAt)} ${fmtTime(sheet.createdAt)}',
      buildPdf: () => buildSheetPdf(store, sheet),
      buildImage: () => buildSheetCard(store, sheet),
      fileName: name,
      shareText: 'Lőlap: ${sheet.total} pont, ${sheet.shots.length} lövés',
    );
  }

  /// Egy edzés jelentése: összesítő és laponként egy oldal.
  factory ReportScreen.session(AppStore store, Session session) => ReportScreen(
    title: 'Edzésjelentés',
    subtitle: session.title.isNotEmpty ? session.title : fmtShortDate(session.date),
    buildPdf: () => buildSessionPdf(store, session),
    fileName: 'edzes_${fileStamp(session.date)}',
    shareText: 'Edzés: ${session.total} pont, ${session.sheets.length} lap',
  );

  final String title;
  final String subtitle;
  final Future<Uint8List> Function() buildPdf;
  final Future<Uint8List> Function()? buildImage;
  final String fileName; // kiterjesztés nélkül
  final String shareText;

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  late Future<Uint8List> _pdf = _start();

  // A hibát a FutureBuilder jeleníti meg; az ignore() csak azt akadályozza meg,
  // hogy kezeletlen hibaként is jelentve legyen, mielőtt a builder feliratkozik.
  Future<Uint8List> _start() => widget.buildPdf()..ignore();
  String? _busy; // 'pdf' | 'print' | 'image'

  Future<void> _run(String what, Future<void> Function() job) async {
    if (_busy != null) return;
    setState(() => _busy = what);
    try {
      await job();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(switch (what) {
            'print' => 'A nyomtatás most nem indult el. Próbáld újra, vagy oszd meg a PDF-et.',
            'image' => 'A kép most nem készült el. Próbáld újra, vagy oszd meg a PDF-et.',
            _ => isDesktop ? 'A mentés most nem sikerült. Próbáld újra.' : 'A megosztás most nem sikerült. Próbáld újra.',
          }),
        ));
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.title),
          Text(widget.subtitle, style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
        ]),
      ),
      body: FutureBuilder<Uint8List>(
        future: _pdf,
        builder: (context, snap) {
          if (snap.hasError) {
            return EmptyState(
              icon: Icons.picture_as_pdf_outlined,
              title: 'A jelentés most nem készült el',
              body: 'Lehet, hogy a lap fotója hiányzik vagy sérült. Próbáld újra; ha nem megy, a lap képként még megosztható.',
              actionLabel: 'Újrapróbálás',
              actionIcon: Icons.refresh,
              onAction: () {
                final next = _start();
                setState(() {
                  _pdf = next;
                });
              },
            );
          }
          if (!snap.hasData) return const _PageSkeleton();
          final bytes = snap.data!;
          return PdfPreview(
            build: (_) async => bytes,
            initialPageFormat: PdfPageFormat.a4,
            useActions: false,
            canChangePageFormat: false,
            canChangeOrientation: false,
            canDebug: false,
            maxPageWidth: 720,
            pdfFileName: '${widget.fileName}.pdf',
            loadingWidget: const _PageSkeleton(),
            scrollViewDecoration: const BoxDecoration(color: kInk),
            pdfPreviewPageDecoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(4),
              boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 16, offset: Offset(0, 6))],
            ),
            onError: (context, _) => const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('Az előnézet itt nem jeleníthető meg, de a PDF megosztható és nyomtatható.',
                    textAlign: TextAlign.center),
              ),
            ),
          );
        },
      ),
      bottomNavigationBar: FutureBuilder<Uint8List>(
        future: _pdf,
        builder: (context, snap) {
          final pdf = snap.data;
          final ready = pdf != null && _busy == null;
          Widget spinnerOr(String key, IconData icon) => _busy == key
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : Icon(icon);
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Row(children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: !ready
                        ? null
                        : () => _run('pdf', () => shareBytes(
                            context, pdf, '${widget.fileName}.pdf', 'application/pdf', widget.shareText)),
                    icon: spinnerOr('pdf', isDesktop ? Icons.save_alt : Icons.ios_share),
                    label: Text(isDesktop ? 'PDF mentése' : 'PDF megosztása'),
                  ),
                ),
                const SizedBox(width: 8),
                Tooltip(
                  message: 'Nyomtatás',
                  child: OutlinedButton(
                    onPressed: !ready ? null : () => _run('print', () => printPdf(pdf, widget.fileName)),
                    style: OutlinedButton.styleFrom(minimumSize: const Size(56, 48), padding: EdgeInsets.zero),
                    child: Semantics(label: 'Nyomtatás', child: spinnerOr('print', Icons.print_outlined)),
                  ),
                ),
                if (widget.buildImage != null) ...[
                  const SizedBox(width: 8),
                  Tooltip(
                    message: isDesktop ? 'Mentés képként' : 'Megosztás képként',
                    child: OutlinedButton(
                      onPressed: _busy != null
                          ? null
                          : () => _run('image', () async {
                              final png = await widget.buildImage!();
                              if (context.mounted) {
                                await shareBytes(context, png, '${widget.fileName}.png', 'image/png', widget.shareText);
                              }
                            }),
                      style: OutlinedButton.styleFrom(minimumSize: const Size(56, 48), padding: EdgeInsets.zero),
                      child: Semantics(label: isDesktop ? 'Mentés képként' : 'Megosztás képként', child: spinnerOr('image', Icons.image_outlined)),
                    ),
                  ),
                ],
              ]),
            ),
          );
        },
      ),
    );
  }
}

/// Betöltés közben egy oldal körvonala, hogy ne ugráljon a képernyő.
class _PageSkeleton extends StatelessWidget {
  const _PageSkeleton();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 180,
          height: 255, // A4 arány
          decoration: BoxDecoration(color: t.colorScheme.surfaceContainerHigh, borderRadius: BorderRadius.circular(4)),
          child: const Center(child: CircularProgressIndicator()),
        ),
        const SizedBox(height: 16),
        Text('Jelentés készítése…', style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant)),
      ]),
    );
  }
}
