// A PDF-jelentés és az eredménykártya elkészül a tesztfotókból.
// REPORT_OUT=<mappa> környezeti változóval a fájlok ki is íródnak (ellenőrzéshez).
import 'dart:io';

import 'package:bullseye/data/models.dart';
import 'package:bullseye/engine/decode.dart';
import 'package:bullseye/engine/pipeline.dart';
import 'package:bullseye/engine/target.dart';
import 'package:bullseye/services/report_images.dart';
import 'package:bullseye/services/report_pdf.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as im;
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:pdf/widgets.dart' as pw;

pw.Font _font(String name) => pw.Font.ttf(ByteData.sublistView(File('assets/fonts/$name').readAsBytesSync()));

Future<void> _loadUiFont() async {
  final l = FontLoader('SpaceGrotesk');
  for (final w in ['400Regular', '500Medium', '700Bold']) {
    l.addFont(Future.value(ByteData.sublistView(File('assets/fonts/SpaceGrotesk_$w.ttf').readAsBytesSync())));
  }
  await l.load();
}

void main() {
  final out = Platform.environment['REPORT_OUT'];
  final fonts = ReportFonts(
    body: _font('NotoSans-Regular.ttf'),
    bold: _font('NotoSans-Bold.ttf'),
    display: _font('SpaceGrotesk_700Bold.ttf'),
  );
  final sheets = <Sheet>[];
  final photos = <Uint8List>[];

  setUpAll(() async {
    await initializeDateFormatting('hu');
    Intl.defaultLocale = 'hu';
    await _loadUiFont();
    const spec = TargetSpec.mdlszGyorspont;
    final names = ['1_eredeti.png', '2_eredeti.png', '3_eredeti.png'];
    final shooters = ['Kovács Anna', 'Szabó Péter', 'Kovács Anna'];
    for (var i = 0; i < names.length; i++) {
      final (rgb, _) = decodeForEngine(File('../testdata/${names[i]}').readAsBytesSync());
      final res = analyze(rgb, TargetSpec.mdlszGyorspont, expected: 15);
      photos.add(im.encodeJpg(im.Image.fromBytes(width: rgb.w, height: rgb.h, bytes: rgb.d.buffer, numChannels: 3)));
      sheets.add(Sheet(
        id: 's$i',
        createdAt: DateTime(2026, 12, 3, 10, 15 + i * 12),
        imagePath: '',
        imageW: rgb.w,
        imageH: rgb.h,
        expectedShots: 15,
        geometry: res.geometry,
        targetId: spec.id,
        name: '${i + 1}. sorozat',
        shooter: shooters[i],
        shots: [
          for (var j = 0; j < res.shots.length; j++)
            Shot(
              id: 'x$i$j',
              x: res.shots[j].x,
              y: res.shots[j].y,
              uncertain: res.shots[j].uncertain,
              detectNote: res.shots[j].reason,
              radius: res.shots[j].radius,
            ),
        ],
      ));
    }
  });

  void save(String name, Uint8List bytes) {
    if (out == null) return;
    Directory(out).createSync(recursive: true);
    File('$out/$name').writeAsBytesSync(bytes);
  }

  testWidgets('lap- és edzésjelentés, eredménykártya', (tester) async {
    await tester.runAsync(() async {
      final items = <SheetReportItem>[];
      for (var i = 0; i < sheets.length; i++) {
        final img = await decodeUiImage(photos[i]);
        final crop = await renderMarkedCrop(img, sheets[i]);
        // a kivágás négyzetes és a céltáblát tartalmazza, nem a teljes fotót
        expect((crop.width - crop.height).abs() <= 2, isTrue);
        expect(crop.width < img.width * 0.95, isTrue);
        items.add(SheetReportItem(sheets[i], await encodeJpg(crop), sheets[i].name));
      }
      final b = ReportBuilder(fonts, generatedAt: DateTime(2026, 12, 3, 12, 0));
      final one = await b.sheetReport(items.first);
      expect(String.fromCharCodes(one.take(5)), '%PDF-');
      save('lap.pdf', one);
      final session = Session(id: 'e', date: DateTime(2026, 12, 3), title: 'Decemberi edzés', sheets: sheets);
      final all = await b.sessionReport(session, items);
      expect(String.fromCharCodes(all.take(5)), '%PDF-');
      expect(all.length, greaterThan(one.length));
      save('edzes.pdf', all);
      final card = await renderShareCard(await decodeUiImage(photos.first), sheets.first, title: sheets.first.name);
      expect(card.sublist(1, 4), [0x50, 0x4E, 0x47]); // PNG
      save('kartya.png', card);
    });
  });

  test('kaliber felirat', () {
    expect(caliberLabel(5.6), '.22 LR');
    expect(caliberLabel(9), '9 mm');
    expect(caliberLabel(4.5), '4,5 mm');
  });
}
