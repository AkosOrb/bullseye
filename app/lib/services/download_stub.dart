import 'dart:typed_data';

bool get canDownload => false;

/// A mentett fájl neve vagy útvonala; null, ha nem történt mentés.
Future<String?> downloadBytes(Uint8List bytes, String name, String mime) async => null;
