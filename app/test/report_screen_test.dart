// A jelentés-előnézet képernyő: betöltés, majd aktív megosztás és nyomtatás gomb.
import 'dart:async';

import 'package:bullseye/ui/report_screen.dart';
import 'package:bullseye/ui/theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('betöltés után a műveletek elérhetők', (tester) async {
    final done = Completer<Uint8List>();
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: ReportScreen(
        title: 'Lőlap-jelentés',
        subtitle: '1. sorozat',
        buildPdf: () => done.future,
        buildImage: () async => Uint8List(0),
        fileName: 'lolap',
        shareText: 'Lőlap',
      ),
    ));
    expect(find.text('Jelentés készítése…'), findsOneWidget);
    final share = find.widgetWithText(FilledButton, 'PDF megosztása');
    expect(tester.widget<FilledButton>(share).onPressed, isNull);
    done.complete(Uint8List.fromList('%PDF-1.4'.codeUnits));
    await tester.pump();
    await tester.pump();
    expect(tester.widget<FilledButton>(share).onPressed, isNotNull);
    expect(find.byTooltip('Nyomtatás'), findsOneWidget);
    expect(find.byTooltip('Megosztás képként'), findsOneWidget);
  });

  testWidgets('hiba esetén újrapróbálható', (tester) async {
    var calls = 0;
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: ReportScreen(
        title: 'Edzésjelentés',
        subtitle: 'ma',
        buildPdf: () async {
          calls++;
          throw StateError('nincs fotó');
        },
        fileName: 'edzes',
        shareText: 'Edzés',
      ),
    ));
    await tester.pump();
    expect(find.text('A jelentés most nem készült el'), findsOneWidget);
    await tester.tap(find.text('Újrapróbálás'));
    await tester.pump();
    expect(calls, 2);
  });
}
