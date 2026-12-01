// Fejlesztői sebességmérés AOT-fordítással (a telefonon futó kódhoz hasonló):
//   dart compile exe tool/bench/bench.dart -o /tmp/bench && /tmp/bench <kimenet>
import 'dart:io';

import 'package:bullseye/engine/decode.dart';
import 'package:bullseye/engine/imaging.dart';
import 'package:bullseye/engine/pipeline.dart';
import 'package:bullseye/engine/target.dart';

void main(List<String> args) {
  final root = args.length > 1 ? args[1] : '../testdata';
  final files = [
    for (final d in [root, '$root/kk'])
      ...Directory(d).listSync().whereType<File>().where((f) => f.path.endsWith('.jpg') || f.path.endsWith('.png')),
  ]..sort((a, b) => a.path.compareTo(b.path));
  final sum = <String, int>{};
  final out = StringBuffer();
  final shotsOut = StringBuffer();
  for (final f in files) {
    final bytes = f.readAsBytesSync();
    final sw = Stopwatch()..start();
    final (rgb, _) = decodeForEngine(bytes);
    final tDec = sw.elapsedMilliseconds;
    engineTimings = {};
    sw.reset();
    final spec = f.path.contains('/kk/')
        ? TargetSpec.mdlszGyorspont.copyWith(pelletDiameterMm: 5.6)
        : TargetSpec.mdlszGyorspont;
    String res;
    try {
      final r = analyze(rgb, spec, expected: null);
      res = 'n=${r.shots.length} total=${r.total}';
      shotsOut.writeln(
        '${f.path} $res ${[for (final s in r.shots) '(${s.x.toStringAsFixed(3)},${s.y.toStringAsFixed(3)},${s.score.score},${s.radius?.toStringAsFixed(3)})']}',
      );
    } catch (e) {
      res = 'ERR $e';
    }
    final tAn = sw.elapsedMilliseconds;
    final t = {'decode': tDec, ...engineTimings!..remove('_'), 'ANALYZE': tAn};
    t.forEach((k, v) => sum[k] = (sum[k] ?? 0) + v);
    out.writeln('${f.path.split('/').last} $res $t');
  }
  out.writeln('SUM $sum');
  stdout.write(out);
  if (args.isNotEmpty) {
    File(args[0]).writeAsStringSync(out.toString());
    File('${args[0]}.shots').writeAsStringSync(shotsOut.toString());
  }
}
