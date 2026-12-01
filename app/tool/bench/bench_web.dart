// Fejlesztői sebességmérés böngészőben (JS és WebAssembly összevetése).
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:bullseye/engine/decode.dart';
import 'package:bullseye/engine/pipeline.dart';
import 'package:bullseye/engine/target.dart';
import 'package:web/web.dart' as web;

Future<void> main() async {
  final out = StringBuffer();
  for (final name in ['9475.jpg', '9488.jpg', '8d1c8a5f_jelolt.jpg']) {
    final resp = await web.window.fetch(name.toJS).toDart;
    final buf = await resp.arrayBuffer().toDart;
    final bytes = Uint8List.view(buf.toDart);
    final sw = Stopwatch()..start();
    final (rgb, _) = decodeForEngine(bytes);
    final td = sw.elapsedMilliseconds;
    sw.reset();
    final r = analyze(rgb, TargetSpec.mdlszGyorspont.copyWith(pelletDiameterMm: 5.6), expected: null);
    out.write('$name decode=$td analyze=${sw.elapsedMilliseconds} n=${r.shots.length}; ');
  }
  web.console.log('RESULT $out'.toJS);
}
