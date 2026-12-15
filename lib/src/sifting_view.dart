import 'dart:math';

import 'package:flutter/material.dart';

/// Shown while the phone is being scanned: a friendly sieve sifting falling files.
class SiftingView extends StatefulWidget {
  const SiftingView(this.message, {super.key, this.title = 'Sifting through your files...', this.progress});
  final String message;
  final String title;
  final double? progress; // null = indeterminate
  @override
  State<SiftingView> createState() => _SiftingViewState();
}

class _SiftingViewState extends State<SiftingView> with SingleTickerProviderStateMixin {
  late final _ctl = AnimationController(vsync: this, duration: const Duration(seconds: 3))..repeat();

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          AnimatedBuilder(
            animation: _ctl,
            builder: (_, _) => CustomPaint(
              size: const Size(280, 260),
              painter: _SievePainter(_ctl.value, Theme.of(context).colorScheme.primary),
            ),
          ),
          const SizedBox(height: 8),
          Text(widget.title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(widget.message, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 16),
          SizedBox(width: 240, child: LinearProgressIndicator(value: widget.progress)),
        ]),
      );
}

class _SievePainter extends CustomPainter {
  _SievePainter(this.t, this.color);
  final double t; // 0..1, loops
  final Color color;

  static const _fileColors = [Colors.orange, Colors.teal, Colors.pink, Colors.amber, Colors.lightBlue];

  @override
  void paint(Canvas c, Size s) {
    final cx = s.width / 2;
    final fill = Paint();

    // Files falling into the sieve.
    for (var i = 0; i < 5; i++) {
      final p = (t + i / 5) % 1.0;
      final x = cx + (i - 2) * 38.0 + sin((t * 2 + i) * pi) * 6;
      final y = -10 + p * s.height * 0.36;
      final alpha = p < 0.85 ? 1.0 : 1 - (p - 0.85) / 0.15;
      fill.color = _fileColors[i].withValues(alpha: alpha);
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x - 11, y, 22, 28), const Radius.circular(4)), fill);
      fill.color = Colors.white.withValues(alpha: alpha * 0.7);
      c.drawRect(Rect.fromLTWH(x - 6, y + 8, 12, 2), fill);
      c.drawRect(Rect.fromLTWH(x - 6, y + 14, 9, 2), fill);
    }

    c.save();
    c.translate(cx, s.height * 0.58);
    c.rotate(sin(t * 2 * pi * 3) * 0.05); // the sieve shakes

    // Bowl with mesh.
    final bowl = Path()..addArc(Rect.fromCenter(center: const Offset(0, -20), width: 180, height: 150), 0, pi)..close();
    fill.color = color.withValues(alpha: 0.18);
    c.drawPath(bowl, fill);
    c.save();
    c.clipPath(bowl);
    final mesh = Paint()
      ..color = color.withValues(alpha: 0.35)
      ..strokeWidth = 1;
    for (var k = -90.0; k <= 90; k += 15) {
      c.drawLine(Offset(k, -20), Offset(k, 60), mesh);
    }
    for (var k = -20.0; k <= 60; k += 15) {
      c.drawLine(Offset(-90, k), Offset(90, k), mesh);
    }
    c.restore();
    c.drawPath(bowl, Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 3);
    fill.color = color;
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: const Offset(0, -20), width: 196, height: 12), const Radius.circular(6)), fill);

    // Face: eyes follow the falling files, plus a smile.
    final look = sin(t * 2 * pi) * 3;
    for (final ex in [-28.0, 28.0]) {
      fill.color = Colors.white;
      c.drawCircle(Offset(ex, 14), 12, fill);
      c.drawCircle(Offset(ex, 14), 12, Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 1.5);
      fill.color = Colors.black87;
      c.drawCircle(Offset(ex + look, 16), 5, fill);
    }
    c.drawArc(Rect.fromCenter(center: const Offset(0, 28), width: 36, height: 22), 0.25, pi - 0.5, false,
        Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 3..strokeCap = StrokeCap.round);
    c.restore();

    // Dust that makes it through the mesh.
    for (var i = 0; i < 6; i++) {
      final p = (t * 1.5 + i / 6) % 1.0;
      fill.color = color.withValues(alpha: (1 - p) * 0.6);
      c.drawCircle(Offset(cx + (i - 2.5) * 12, s.height * 0.58 + 58 + p * 40), 2.5, fill);
    }
  }

  @override
  bool shouldRepaint(_SievePainter old) => old.t != t;
}

/// Shown when there is no usable phone: the same sieve, knocked out (X eyes), files spilled around it.
class DeadSieveView extends StatelessWidget {
  const DeadSieveView(this.message, {super.key});
  final String message;

  @override
  Widget build(BuildContext context) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          CustomPaint(size: const Size(280, 240), painter: _DeadSievePainter(Theme.of(context).colorScheme.primary)),
          const SizedBox(height: 8),
          Text(message, style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
        ]),
      );
}

class _DeadSievePainter extends CustomPainter {
  _DeadSievePainter(this.color);
  final Color color;

  static const _fileColors = [Colors.orange, Colors.teal, Colors.pink, Colors.amber];

  @override
  void paint(Canvas c, Size s) {
    final fill = Paint();
    final cx = s.width / 2, ground = s.height - 24;

    // Shadow on the ground.
    fill.color = color.withValues(alpha: 0.12);
    c.drawOval(Rect.fromCenter(center: Offset(cx, ground + 6), width: 230, height: 22), fill);

    // Files that fell out, lying around.
    final spots = [(-112.0, 0.5), (-84.0, -0.3), (88.0, 0.35), (116.0, -0.55)];
    for (var i = 0; i < spots.length; i++) {
      c.save();
      c.translate(cx + spots[i].$1, ground - 6);
      c.rotate(spots[i].$2 + pi / 2.4);
      fill.color = _fileColors[i].withValues(alpha: 0.75);
      c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-11, -14, 22, 28), const Radius.circular(4)), fill);
      fill.color = Colors.white.withValues(alpha: 0.6);
      c.drawRect(const Rect.fromLTWH(-6, -6, 12, 2), fill);
      c.drawRect(const Rect.fromLTWH(-6, 0, 9, 2), fill);
      c.restore();
    }

    // The sieve, tipped over on its side.
    c.save();
    c.translate(cx, ground - 62);
    c.rotate(-0.3);
    final bowl = Path()..addArc(Rect.fromCenter(center: const Offset(0, -20), width: 180, height: 150), 0, pi)..close();
    fill.color = color.withValues(alpha: 0.18);
    c.drawPath(bowl, fill);
    c.save();
    c.clipPath(bowl);
    final mesh = Paint()
      ..color = color.withValues(alpha: 0.35)
      ..strokeWidth = 1;
    for (var k = -90.0; k <= 90; k += 15) {
      c.drawLine(Offset(k, -20), Offset(k, 60), mesh);
    }
    for (var k = -20.0; k <= 60; k += 15) {
      c.drawLine(Offset(-90, k), Offset(90, k), mesh);
    }
    c.restore();
    c.drawPath(bowl, Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 3);
    fill.color = color;
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: const Offset(0, -20), width: 196, height: 12), const Radius.circular(6)), fill);

    // X eyes and a flat, wobbly mouth.
    final x = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    for (final ex in [-28.0, 28.0]) {
      c.drawLine(Offset(ex - 9, 6), Offset(ex + 9, 24), x);
      c.drawLine(Offset(ex + 9, 6), Offset(ex - 9, 24), x);
    }
    final mouth = Path()
      ..moveTo(-16, 40)
      ..quadraticBezierTo(-8, 34, 0, 40)
      ..quadraticBezierTo(8, 46, 16, 40);
    c.drawPath(mouth, x..strokeWidth = 3);
    c.restore();
  }

  @override
  bool shouldRepaint(_DeadSievePainter old) => old.color != color;
}
