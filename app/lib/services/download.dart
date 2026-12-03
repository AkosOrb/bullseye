// Fájl mentése: böngészőben letöltés, asztali gépen „Mentés másként” ablak.
// Telefonon nincs rá szükség, ott a rendszer megosztó menüje van.
export 'download_stub.dart' if (dart.library.js_interop) 'download_web.dart' if (dart.library.io) 'download_io.dart';
