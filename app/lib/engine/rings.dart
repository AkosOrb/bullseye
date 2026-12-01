// Gyűrűmodell: a mért gyűrűkörökből folytonos "gyűrűkoordináta".
import 'dart:math' as math;
import 'dart:typed_data';

import 'calibrate.dart';
import 'imaging.dart';
import 'target.dart';

class RingModel {
  final TargetSpec spec;
  late final Float64List n, cx, cy, r;
  final Map<int, double> halfWidth = {};
  final double spacing;

  RingModel(Calibration cal, TargetSpec spec) : this.fromFits(cal.ringFits, cal.spacing, spec);

  RingModel.fromFits(Map<int, RingFit> fits, this.spacing, this.spec) {
    final ks = fits.keys.toList()..sort((a, b) => spec.ringRadius(a).compareTo(spec.ringRadius(b)));
    final nn = [for (final k in ks) spec.ringRadius(k)];
    final xx = [for (final k in ks) fits[k]!.cx];
    final yy = [for (final k in ks) fits[k]!.cy];
    final rr = [for (final k in ks) fits[k]!.r];
    for (final k in ks) {
      halfWidth[k] = fits[k]!.halfWidth;
    }
    var sx = 0.0, sy = 0.0;
    if (nn.length >= 2) {
      sx = (xx[1] - xx[0]) / (nn[1] - nn[0]);
      sy = (yy[1] - yy[0]) / (nn[1] - nn[0]);
    }
    n = Float64List.fromList([0.0, ...nn]);
    cx = Float64List.fromList([xx[0] - sx * nn[0], ...xx]);
    cy = Float64List.fromList([yy[0] - sy * nn[0], ...yy]);
    r = Float64List.fromList([0.0, ...rr]);
  }

  double _interp(double t, List<double> arr) {
    if (t > n.last) {
      final slope = (arr.last - arr[arr.length - 2]) / (n.last - n[n.length - 2]);
      return arr.last + slope * (t - n.last);
    }
    return interp(t, n, arr);
  }

  (double, double, double) circle(double t) => (_interp(t, cx), _interp(t, cy), _interp(t, r));
  (double, double, double) ringCircle(int k) => circle(spec.ringRadius(k));

  (double, double) point(double t, double phi) {
    final (x, y, rr) = circle(t);
    return (x + rr * math.cos(phi), y + rr * math.sin(phi));
  }

  double _invertR(double d) {
    if (d > r.last) {
      final slope = (n.last - n[n.length - 2]) / (r.last - r[r.length - 2]);
      return n.last + slope * (d - r.last);
    }
    return interp(d, r, n);
  }

  /// A [coords] gyors, egész képre szóló változata: a [size]×[size] kép minden
  /// képpontjára kiszámolja a (t, phi) értéket. Pontosan ugyanazt adja, mint a
  /// [coords] (ugyanazok a műveletek ugyanabban a sorrendben), csak a
  /// segédtömbök helyi változókban vannak és nincs rekord-foglalás.
  /// Visszaadja a legnagyobb t értéket a [valid] képpontokon.
  double fillCoords(int size, Float32List tOut, Float32List phiOut, Uint8List valid) {
    final n = this.n, cx = this.cx, cy = this.cy, r = this.r;
    final m = n.length;
    final nLast = n[m - 1], nPrev = n[m - 2], n0 = n[0];
    final dn = nLast - nPrev;
    final cxL = cx[m - 1], cxP = cx[m - 2], cyL = cy[m - 1], cyP = cy[m - 2];
    final rL = r[m - 1], rP = r[m - 2], r0 = r[0];
    final slopeR = (nLast - nPrev) / (rL - rP);
    final cx1 = cx[1], cy1 = cy[1];
    final sp = spacing;
    var tMax = 0.0;
    var ox = 0.0, oy = 0.0;
    // _center(t) -> (ox, oy), az _interp-pel azonos műveletekkel
    void center(double t) {
      if (t > nLast) {
        ox = cxL + (cxL - cxP) / dn * (t - nLast);
        oy = cyL + (cyL - cyP) / dn * (t - nLast);
        return;
      }
      if (t <= n0) {
        ox = cx[0];
        oy = cy[0];
        return;
      }
      if (t >= nLast) {
        ox = cxL;
        oy = cyL;
        return;
      }
      var lo = 0, hi = m - 1;
      while (hi - lo > 1) {
        final mid = (lo + hi) >> 1;
        if (n[mid] <= t) {
          lo = mid;
        } else {
          hi = mid;
        }
      }
      final f = (t - n[lo]) / (n[hi] - n[lo]);
      ox = cx[lo] + f * (cx[hi] - cx[lo]);
      oy = cy[lo] + f * (cy[hi] - cy[lo]);
    }

    double invertR(double d) {
      if (d > rL) return nLast + slopeR * (d - rL);
      if (d <= r0) return n0;
      if (d >= rL) return nLast;
      var lo = 0, hi = m - 1;
      while (hi - lo > 1) {
        final mid = (lo + hi) >> 1;
        if (r[mid] <= d) {
          lo = mid;
        } else {
          hi = mid;
        }
      }
      final f = (d - r[lo]) / (r[hi] - r[lo]);
      return n[lo] + f * (n[hi] - n[lo]);
    }

    for (var y = 0; y < size; y++) {
      final yd = y.toDouble();
      for (var xi = 0; xi < size; xi++) {
        final x = xi.toDouble();
        var t = math.sqrt((x - cx1) * (x - cx1) + (yd - cy1) * (yd - cy1)) / sp;
        for (var k = 0; k < 6; k++) {
          center(t);
          final t2 = invertR(math.sqrt((x - ox) * (x - ox) + (yd - oy) * (yd - oy)));
          if (t2 == t) break;
          t = t2;
        }
        center(t);
        final i = y * size + xi;
        tOut[i] = t;
        phiOut[i] = math.atan2(yd - oy, x - ox);
        if (valid[i] != 0 && t > tMax) tMax = t;
      }
    }
    return tMax;
  }

  /// Képpont -> (t, phi).
  (double, double) coords(double x, double y) {
    var t = math.sqrt((x - cx[1]) * (x - cx[1]) + (y - cy[1]) * (y - cy[1])) / spacing;
    for (var i = 0; i < 6; i++) {
      final (ccx, ccy, _) = circle(t);
      t = _invertR(math.sqrt((x - ccx) * (x - ccx) + (y - ccy) * (y - ccy)));
    }
    final (ccx, ccy, _) = circle(t);
    return (t, math.atan2(y - ccy, x - ccx));
  }

  /// Előjeles távolság a k gyűrű pontozási szélétől (a vonal külső széle).
  double halfWidthOf(int k) {
    final hw = halfWidth[k];
    if (hw != null) return hw;
    final vals = halfWidth.values.where((v) => v > 0).toList();
    return vals.isEmpty ? 0.0 : median(vals);
  }

  double signedDistToRing(double x, double y, int k) {
    final (ccx, ccy, rr) = ringCircle(k);
    final hw = halfWidthOf(k);
    return math.sqrt((x - ccx) * (x - ccx) + (y - ccy) * (y - ccy)) - (rr + hw);
  }
}
