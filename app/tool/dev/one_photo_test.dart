import 'dart:io';
import 'package:bullseye/engine/decode.dart';
import 'package:bullseye/engine/pipeline.dart';
import 'package:bullseye/engine/target.dart';
import 'package:bullseye/engine/split.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('one', () {
    kEngineDebug = true;
    splitDebug = true;
    debugDump = (n, b) => File('/tmp/claude-0/new/dbg_$n.pgm').writeAsBytesSync(b);
    final f = File(Platform.environment['PHOTO']!);
    final (rgb, scale) = decodeForEngine(f.readAsBytesSync());
    // ignore: avoid_print
    print('scale $scale');
    analyze(rgb, TargetSpec.mdlszGyorspont, expected: null);
  }, timeout: const Timeout(Duration(minutes: 3)));
}
