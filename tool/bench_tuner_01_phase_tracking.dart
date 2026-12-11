import 'dart:io';
import 'dart:math' as m;

void main(List<String> args) {
  const fs = 48000;
  final hop = args.isEmpty ? 240 : int.parse(args[0]);
  final offset = args.length < 2 ? 0.0 : double.parse(args[1]);
  final blockCount = fs * 5 ~/ hop;
  final ref = 27.5 * m.pow(2, offset / 1200);
  const f = 27.5, step = 20.0;
  for (final snr in [double.infinity, 30.0]) {
    final r = m.Random(42);
    double phase = 0, prev = 0;
    bool first = true;
    double max = 0, lo = 999, hi = -999;
    int crossing = -1, admitted = 0, measured = 0;
    final watch = Stopwatch()..start();
    for (int block = 0; block < blockCount; block++) {
      double ss = 0, cc = 0, sc = 0, sx = 0, cx = 0, xx = 0;
      for (int j = 0; j < hop; j++) {
        final i = block * hop + j;
        final hz = i < 3 * fs ? f : f * m.pow(2, step / 1200);
        final x =
            m.sin(phase) +
            (snr.isInfinite
                ? 0
                : 0.0316227766 * m.sqrt(1.5) * (2 * r.nextDouble() - 1));
        final p = 2 * m.pi * ref * i / fs;
        final s = m.sin(p), c = m.cos(p);
        xx += x * x;
        ss += s * s;
        cc += c * c;
        sc += s * c;
        sx += s * x;
        cx += c * x;
        phase += 2 * m.pi * hz / fs;
      }
      final den = ss * cc - sc * sc;
      final a = (sx * cc - cx * sc) / den;
      final b = (cx * ss - sx * sc) / den;
      final residual = m.sqrt(m.max(0.0, (xx - a * sx - b * cx) / hop));
      if (block * hop >= fs && block * hop < 3 * fs) {
        measured++;
        if (residual < 0.001) admitted++;
      }
      final angle = m.atan2(b, a);
      if (!first) {
        var d = angle - prev;
        while (d > m.pi) {
          d -= 2 * m.pi;
        }
        while (d < -m.pi) {
          d += 2 * m.pi;
        }
        final hz = ref + d * fs / (2 * m.pi * hop);
        final cents = 1200 * m.log(hz / f) / m.ln2;
        if (block * hop >= fs && block * hop < 3 * fs) {
          max = m.max(max, cents.abs());
          lo = m.min(lo, cents);
          hi = m.max(hi, cents);
        }
        if (block * hop >= 3 * fs && crossing < 0 && cents >= 18) {
          crossing = block;
        }
      }
      prev = angle;
      first = false;
    }
    watch.stop();
    stdout.writeln(
      'snr=$snr ref_offset=$offset admitted=$admitted/$measured maxabs=$max spread=${hi - lo} t90_ms=${((crossing + 1) * hop - 3 * fs) * 1000 / fs} us/block=${watch.elapsedMicroseconds / blockCount}',
    );
  }
}
