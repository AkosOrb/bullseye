import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:path/path.dart' as p;

import '../platform.dart';

bool get canDownload => isDesktop;

/// Asztali gépen „Mentés másként” ablak; a mentett fájl útvonala, vagy null,
/// ha a felhasználó bezárta az ablakot.
Future<String?> downloadBytes(Uint8List bytes, String name, String mime) async {
  if (!isDesktop) return null;
  final ext = p.extension(name).replaceFirst('.', '');
  final loc = await getSaveLocation(
    suggestedName: name,
    acceptedTypeGroups: [
      XTypeGroup(label: ext == 'pdf' ? 'PDF dokumentum' : 'Kép', extensions: [ext], mimeTypes: [mime]),
    ],
  );
  if (loc == null) return null;
  var path = loc.path;
  if (p.extension(path).isEmpty) path = '$path.$ext';
  await File(path).writeAsBytes(bytes, flush: true);
  return path;
}
