import 'dart:io';

import 'package:bullseye/data/models.dart';
import 'package:bullseye/data/stats.dart';
import 'package:bullseye/data/store.dart';
import 'package:bullseye/main.dart';
import 'package:bullseye/ui/sheet_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('hu');
    Intl.defaultLocale = 'hu';
  });

  testWidgets('üres kezdőképernyő: cím, magyarázat és fotózás gomb', (tester) async {
    final dir = Directory.systemTemp.createTempSync('bullseye_test');
    final store = await tester.runAsync(() => AppStore.open(dir: dir.path));
    await tester.pumpWidget(BullseyeApp(store: store!));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Még nincs kiértékelt lap'), findsOneWidget);
    expect(find.text('Lap fotózása'), findsWidgets);
    expect(find.text('Edzések'), findsWidgets);
  });

  testWidgets('részletek táblázat: gyűrűnkénti eloszlás és legjobb lövés', (tester) async {
    final shots = [
      Shot(id: 'a', x: 0, y: 0, override: 10),
      Shot(id: 'b', x: 0, y: 0, override: 10),
      Shot(id: 'c', x: 0, y: 0, override: 7),
    ];
    final views = [for (var i = 0; i < shots.length; i++) ShotView(shots[i], i + 1, null)];
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SheetDetails(views: views))));
    expect(find.text('27'), findsOneWidget); // összesen
    expect(find.text('10 pont'), findsWidgets);
    expect(find.text('2 lövés'), findsOneWidget);
  });

  test('lap neve és lövője mentődik, rangsor lövőnként', () {
    Sheet mk(String shooter, int pts) => Sheet(
          id: '$shooter$pts',
          createdAt: DateTime(2026, 11, 18),
          imagePath: '',
          imageW: 10,
          imageH: 10,
          expectedShots: 1,
          geometry: null,
          targetId: 'mdlsz_gyorspont',
          shots: [Shot(id: 'x', x: 0, y: 0, override: pts)],
          shooter: shooter,
        );
    final a = mk('Anna', 10)..name = 'Döntő';
    final back = Sheet.fromJson(a.toJson());
    expect(back.name, 'Döntő');
    expect(back.shooter, 'Anna');
    final r = shooterRanking([a, mk('Bence', 12), mk('Anna', 5), mk('', 13)]);
    expect([for (final x in r) x.name], ['Anna', 'Bence']);
    expect(r.first.total, 15);
    expect(r.first.sheets, 2);
  });

  test('MOA: a csoport közepének eltolódása 15 és 25 méterre', () {
    // 1 MOA 25 m-en ≈ 7,27 mm, 15 m-en ≈ 4,36 mm
    expect(moaOf(7.272, 25), closeTo(1.0, 0.01));
    expect(moaOf(4.363, 15), closeTo(1.0, 0.01));
    final g = groupStats([(10.0, -5.0), (12.0, -3.0), (8.0, -4.0)])!;
    final m = g.moaOffsets;
    expect(m.map((e) => e.distM), [15, 25]);
    expect(m[0].horizontal, greaterThan(0));
    expect(m[0].vertical, lessThan(0));
    expect(m[0].total, greaterThan(m[1].total));
    expect(m[0].horizontalText, endsWith('jobbra'));
    expect(m[1].verticalText, endsWith('le'));
  });

  test('javasolt célzási pont: a csoport közepének tükörképe', () {
    final g = groupStats([(20.0, 10.0), (22.0, 12.0), (18.0, 8.0)])!;
    expect(g.hasAim, isTrue);
    expect(g.aimX, closeTo(-20, 1e-9));
    expect(g.aimY, closeTo(-10, 1e-9));
    expect(g.aimText(), contains('balra lent'));
    expect(g.aimText(), contains('11-es gyűrűben'));
    final c = groupStats([(1.0, 0.0), (-1.0, 0.0), (0.0, 1.0)])!;
    expect(c.hasAim, isFalse);
  });
}
