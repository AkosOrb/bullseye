// Képek az exporthoz: a céltáblára vágott, jelölt lapfotó (a PDF-be) és egy
// megosztható eredménykártya (PNG) az app sötét arculatával.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image/image.dart' as im;
import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/stats.dart';
import '../ui/sheet_painter.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart' show fmtDate, fmtNum, fmtTime;
import 'report_pdf.dart' show caliberLabel;

Future<ui.Image> decodeUiImage(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  return (await codec.getNextFrame()).image;
}

/// A céltábla (a legkülső gyűrű és minden lövés) köré vágott, négyzetes
/// terület a fotón. Felismert gyűrűk nélkül a teljes kép.
Rect targetCrop(Sheet sheet, Size image) {
  final g = sheet.geometry;
  final full = Offset.zero & image;
  if (g == null) return full;
  var l = double.infinity, t = double.infinity, r = -double.infinity, b = -double.infinity;
  void add(double x, double y, [double pad = 0]) {
    l = math.min(l, x - pad);
    t = math.min(t, y - pad);
    r = math.max(r, x + pad);
    b = math.max(b, y + pad);
  }

  for (final (x, y) in g.ringOutlineOrig(1, n: 72)) {
    add(x, y);
  }
  final pr = g.pelletRadiusOrig;
  for (final s in sheet.shots) {
    add(s.x, s.y, (s.radius ?? pr) * 3);
  }
  var rect = Rect.fromLTRB(l, t, r, b);
  final side = math.max(rect.width, rect.height) * 1.08;
  rect = Rect.fromCenter(center: rect.center, width: side, height: side);
  // A céltábla középre kerül; ahol a fotó szűkebb a kivágásnál, ott a
  // kimaradó részt papírszín tölti ki.
  return rect.width < 50 ? full : rect;
}

/// A lap fotója a jelölésekkel, a céltáblára vágva, legfeljebb [maxSide] px oldalú.
Future<ui.Image> renderMarkedCrop(ui.Image img, Sheet sheet, {int maxSide = 1600}) async {
  final size = Size(img.width.toDouble(), img.height.toDouble());
  final crop = targetCrop(sheet, size);
  final k = math.min(1.0, maxSide / math.max(crop.width, crop.height));
  final outW = (crop.width * k).round(), outH = (crop.height * k).round();
  final rec = ui.PictureRecorder();
  final canvas = Canvas(rec, Rect.fromLTWH(0, 0, outW.toDouble(), outH.toDouble()));
  canvas
    ..scale(k)
    ..translate(-crop.left, -crop.top);
  canvas.drawRect(crop, Paint()..color = const Color(0xFFEDEAE3));
  canvas.drawImage(img, Offset.zero, Paint()..filterQuality = FilterQuality.medium);
  SheetPainter(
    views: sheet.views(),
    imageSize: size,
    pelletRadius: sheet.geometry?.pelletRadiusOrig ?? 10,
    labelScale: math.max(crop.width, crop.height) / 500,
    labelBounds: crop,
  ).paint(canvas, size);
  return rec.endRecording().toImage(outW, outH);
}

Future<Uint8List> encodePng(ui.Image img) async =>
    (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();

/// JPEG a PDF-be (sokkal kisebb, mint a PNG).
Future<Uint8List> encodeJpg(ui.Image img, {int quality = 86}) async {
  final data = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  final pic = im.Image.fromBytes(width: img.width, height: img.height, bytes: data.buffer, numChannels: 4);
  return im.encodeJpg(pic, quality: quality);
}

/// Megosztható eredménykártya: fejléc a ponttal, a jelölt céltábla,
/// gyűrűnkénti darabszám és a csoport eltolódása.
Future<Uint8List> renderShareCard(ui.Image img, Sheet sheet, {String? title}) async {
  const w = 1080.0, pad = 56.0, inner = w - 2 * pad;
  final views = sheet.views();
  final total = views.fold<int>(0, (a, v) => a + v.score);
  final group = groupStats(shotOffsets(sheet));
  final crop = await renderMarkedCrop(img, sheet, maxSide: 1400);

  final rec = ui.PictureRecorder();
  final canvas = Canvas(rec, const Rect.fromLTWH(0, 0, w, 4000));
  canvas.drawRect(const Rect.fromLTWH(0, 0, w, 4000), Paint()..color = kInk);

  TextPainter text(String s, double size,
      {Color color = kCream, FontWeight weight = FontWeight.w500, double? maxW, double spacing = 0}) =>
      TextPainter(
        text: TextSpan(
          text: s,
          style: TextStyle(
            fontFamily: kFont,
            fontSize: size,
            color: color,
            fontWeight: weight,
            letterSpacing: spacing,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 2,
        ellipsis: '…',
      )..layout(maxWidth: maxW ?? inner);

  var y = pad;
  // fejléc: bal oldalt cím, jobbra a pontszám
  final score = text('$total', 132, weight: FontWeight.w700, spacing: -4);
  final scoreSub = text('pont · ${views.length} lövés', 26, color: kTaupe);
  final leftW = inner - math.max(score.width, scoreSub.width) - 24;
  final kicker = text('LŐLAP', 24, color: kOrange, weight: FontWeight.w700, spacing: 4, maxW: leftW);
  final ttl = text(title ?? (sheet.name.trim().isNotEmpty ? sheet.name.trim() : fmtDate(sheet.createdAt)), 44,
      weight: FontWeight.w700, maxW: leftW);
  final meta = text(
      [
        fmtTime(sheet.createdAt),
        if (sheet.shooter.trim().isNotEmpty) sheet.shooter.trim(),
        caliberLabel(sheet.spec.pelletDiameterMm),
      ].join('  ·  '),
      26,
      color: kTaupe,
      maxW: leftW);
  final leftH = kicker.height + 8 + ttl.height + 8 + meta.height;
  final rightH = score.height + scoreSub.height;
  final headH = math.max(leftH, rightH);
  var ly = y + headH - leftH;
  kicker.paint(canvas, Offset(pad, ly));
  ly += kicker.height + 8;
  ttl.paint(canvas, Offset(pad, ly));
  ly += ttl.height + 8;
  meta.paint(canvas, Offset(pad, ly));
  final rx = w - pad;
  score.paint(canvas, Offset(rx - score.width, y + headH - rightH));
  scoreSub.paint(canvas, Offset(rx - scoreSub.width, y + headH - scoreSub.height));
  y += headH + 32;

  // a jelölt céltábla
  final imgH = inner * crop.height / crop.width;
  final dst = Rect.fromLTWH(pad, y, inner, imgH);
  canvas.save();
  canvas.clipRRect(RRect.fromRectAndRadius(dst, const Radius.circular(24)));
  canvas.drawImageRect(crop, Rect.fromLTWH(0, 0, crop.width.toDouble(), crop.height.toDouble()), dst,
      Paint()..filterQuality = FilterQuality.medium);
  canvas.restore();
  y += imgH + 36;

  // gyűrűnkénti darabszám csempékben
  final dist = ringDistribution(views);
  if (dist.isNotEmpty) {
    final lbl = text('GYŰRŰNKÉNT', 22, color: kTaupe, weight: FontWeight.w700, spacing: 3);
    lbl.paint(canvas, Offset(pad, y));
    y += lbl.height + 14;
    var x = pad;
    const chipH = 64.0, gap = 12.0;
    for (final d in dist) {
      final num = text('${d.score}', 32, weight: FontWeight.w700, color: kInk);
      final cnt = text('×${d.count}', 26, color: kInk.withValues(alpha: 0.7));
      final cw = 22 + num.width + 8 + cnt.width + 22;
      if (x + cw > w - pad) {
        x = pad;
        y += chipH + gap;
      }
      final col = d.score >= sheet.spec.ringCount - 2
          ? kOrange
          : d.score >= sheet.spec.blackOuterRing + 1
              ? kYellow
              : kTaupe;
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, cw, chipH), const Radius.circular(14)),
          Paint()..color = col);
      num.paint(canvas, Offset(x + 22, y + (chipH - num.height) / 2));
      cnt.paint(canvas, Offset(x + 22 + num.width + 8, y + (chipH - cnt.height) / 2 + 2));
      x += cw + gap;
    }
    y += chipH + 32;
  }

  // a csoport eltolódása
  if (group != null && group.n >= 3) {
    final d = text(group.describe(), 30, weight: FontWeight.w700);
    d.paint(canvas, Offset(pad, y));
    y += d.height + 8;
    final moa = text(
        [
          for (final m in group.moaOffsets) '${m.distM} m: ${fmtNum(m.total)} MOA',
          'szórás ${fmtNum(group.spread, 0)} mm',
        ].join('   ·   '),
        26,
        color: kTaupe);
    moa.paint(canvas, Offset(pad, y));
    y += moa.height + 32;
  }

  // lábléc
  canvas.drawRect(Rect.fromLTWH(pad, y, inner, 2), Paint()..color = kTaupe.withValues(alpha: 0.4));
  y += 20;
  final brand = text('BULLSEYE', 22, weight: FontWeight.w700, spacing: 4);
  final sub = text('lőlap-kiértékelő', 22, color: kTaupe);
  brand.paint(canvas, Offset(pad, y));
  sub.paint(canvas, Offset(pad + brand.width + 14, y));
  y += brand.height + pad - 12;

  final out = await rec.endRecording().toImage(w.toInt(), y.ceil());
  return encodePng(out);
}
