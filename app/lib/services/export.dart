// Export: PDF-jelentés (lap vagy edzés), eredménykártya képként, megosztás és nyomtatás.
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../data/models.dart';
import '../platform.dart';
import '../data/stats.dart';
import '../data/store.dart';
import '../ui/widgets.dart';
import 'download.dart';
import 'report_images.dart';
import 'report_pdf.dart';

ReportFonts? _fonts;

Future<ReportFonts> loadReportFonts() async {
  if (_fonts != null) return _fonts!;
  Future<pw.Font> f(String name) async => pw.Font.ttf(await rootBundle.load('assets/fonts/$name'));
  return _fonts = ReportFonts(
    body: await f('NotoSans-Regular.ttf'),
    bold: await f('NotoSans-Bold.ttf'),
    display: await f('SpaceGrotesk_700Bold.ttf'),
  );
}

/// A lap jelölt, céltáblára vágott fotója JPEG-ben (a PDF-hez).
Future<Uint8List?> markedCropJpg(AppStore store, Sheet sheet) async {
  final bytes = await store.imageBytes(sheet);
  if (bytes == null) return null;
  final img = await decodeUiImage(bytes);
  return encodeJpg(await renderMarkedCrop(img, sheet));
}

String _sheetTitle(Sheet sheet) =>
    sheet.name.trim().isNotEmpty ? sheet.name.trim() : '${fmtShortDate(sheet.createdAt)} ${fmtTime(sheet.createdAt)}';

Future<Uint8List> buildSheetPdf(AppStore store, Sheet sheet) async {
  final b = ReportBuilder(await loadReportFonts());
  return b.sheetReport(SheetReportItem(sheet, await markedCropJpg(store, sheet), _sheetTitle(sheet)));
}

List<Sheet> sessionSheets(Session s) => [...s.sheets]..sort((a, b) => a.createdAt.compareTo(b.createdAt));

Future<Uint8List> buildSessionPdf(AppStore store, Session session) async {
  final b = ReportBuilder(await loadReportFonts());
  final sheets = sessionSheets(session);
  final items = [
    for (var i = 0; i < sheets.length; i++)
      SheetReportItem(sheets[i], await markedCropJpg(store, sheets[i]), sheetTitle(sheets[i], i + 1)),
  ];
  return b.sessionReport(session, items);
}

/// Megosztható eredménykártya (PNG).
Future<Uint8List> buildSheetCard(AppStore store, Sheet sheet) async {
  final bytes = await store.imageBytes(sheet);
  if (bytes == null) throw StateError('A lap fotója nem található.');
  return renderShareCard(await decodeUiImage(bytes), sheet, title: _sheetTitle(sheet));
}

String fileStamp(DateTime d) =>
    '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}_${d.hour.toString().padLeft(2, '0')}${d.minute.toString().padLeft(2, '0')}';

/// Fájl megosztása a rendszer megosztó menüjével. Asztali gépen „Mentés
/// másként” ablak nyílik; böngészőben, ha a megosztás nem érhető el, letöltés.
Future<void> shareBytes(BuildContext context, Uint8List bytes, String name, String mime, String text) async {
  if (isDesktop) {
    final path = await downloadBytes(bytes, name, mime);
    if (path != null && context.mounted) {
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Mentve: $path')));
    }
    return;
  }
  final box = context.findRenderObject() as RenderBox?;
  try {
    final r = await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, mimeType: mime, name: name)],
        fileNameOverrides: [name],
        text: text,
        sharePositionOrigin: box == null || !box.hasSize ? null : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
    if (r.status != ShareResultStatus.unavailable) return;
  } catch (_) {
    if (!canDownload) rethrow;
  }
  if (canDownload) await downloadBytes(bytes, name, mime);
}

/// A rendszer nyomtatási párbeszédablaka (telefonon, asztali gépen és böngészőben is).
Future<void> printPdf(Uint8List pdf, String name) => Printing.layoutPdf(onLayout: (_) async => pdf, name: name);
