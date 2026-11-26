import 'dart:io';
import 'package:bullseye/engine/decode.dart';
import 'package:bullseye/engine/pipeline.dart';
import 'package:bullseye/engine/target.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final dir = Platform.environment['PHOTOS'] ?? '/tmp/claude-0/new';
  for (final f in Directory(dir).listSync().whereType<File>().where((f) => f.path.endsWith('.jpg')).toList()..sort((a, b) => a.path.compareTo(b.path))) {
    test(f.path, () {
      final (rgb, scale) = decodeForEngine(f.readAsBytesSync());
      final cal = double.tryParse(Platform.environment['CAL'] ?? '');
      final spec = cal == null ? TargetSpec.mdlszGyorspont : TargetSpec.mdlszGyorspont.copyWith(pelletDiameterMm: cal);
      try {
        final res = analyze(rgb, spec, expected: null);
        final g = res.geometry;
        final (cx, cy) = g.centerOrig;
        final out = StringBuffer('${f.path} scale=$scale center=(${(cx * scale).round()},${(cy * scale).round()}) sp=${(g.pxPerSpacingOrig * scale).toStringAsFixed(1)} rings=${(g.ringFits.keys.toList()..sort())} n=${res.shots.length} total=${res.total}\n');
        for (final s in res.shots) {
          out.writeln('  (${(s.x * scale).round()},${(s.y * scale).round()}) ${s.score.score}${s.flagged ? '?' : ''} ${s.reason}');
        }
        File('${f.path}.txt').writeAsStringSync(out.toString());
        // ignore: avoid_print
        print(out);
      } catch (e) {
        // ignore: avoid_print
        print('${f.path}: HIBA $e');
        File('${f.path}.txt').writeAsStringSync('ERR $e');
      }
    }, timeout: const Timeout(Duration(minutes: 3)));
  }
}
