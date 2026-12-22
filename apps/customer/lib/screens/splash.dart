import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

/// Opening animation: the logo on white, a light-orange wave rises, then the brand
/// orange fills the screen, the slogan fades in and the splash slides away.
class SplashIntro extends StatefulWidget {
  const SplashIntro({super.key, required this.child});
  final Widget child;
  @override
  State<SplashIntro> createState() => _SplashIntroState();
}

class _SplashIntroState extends State<SplashIntro> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed && mounted) setState(() => _done = true);
    })
    ..forward();
  bool _done = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  // 0..1 progress of [a, b] within the controller, eased.
  double _seg(double a, double b, [Curve curve = Curves.easeInOutCubic]) =>
      curve.transform(((_c.value - a) / (b - a)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    if (_done) return widget.child;
    return Stack(children: [
      Positioned.fill(child: widget.child),
      Positioned.fill(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final size = MediaQuery.sizeOf(context);
            final logoIn = _seg(0.0, 0.18, Curves.easeOutBack);
            final wave1 = _seg(0.16, 0.48);
            final wave2 = _seg(0.36, 0.66);
            final slogan = _seg(0.62, 0.78, Curves.easeOut);
            final out = _seg(0.84, 1.0, Curves.easeInCubic);
            final onOrange = wave2 > 0.55;
            return Transform.translate(
              offset: Offset(-size.width * out, 0),
              child: GestureDetector(
                onTap: () => _c.animateTo(1, duration: const Duration(milliseconds: 250)),
                child: Material(
                  color: Colors.white,
                  child: Stack(fit: StackFit.expand, children: [
                    CustomPaint(painter: _Wave(progress: wave1, color: const Color(0xFFFFC069), tilt: 1)),
                    CustomPaint(painter: _Wave(progress: wave2, color: Brand.orange, tilt: -1)),
                    Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Transform.scale(
                          scale: 0.6 + 0.4 * logoIn,
                          child: Opacity(
                            opacity: logoIn.clamp(0.0, 1.0),
                            child: Row(mainAxisSize: MainAxisSize.min, textDirection: TextDirection.rtl, children: [
                              Container(
                                width: 64,
                                height: 64,
                                decoration: BoxDecoration(
                                  color: onOrange ? Colors.white : Brand.orange,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Icon(Icons.delivery_dining, size: 44, color: onOrange ? Brand.orange : Colors.white),
                              ),
                              const SizedBox(width: 12),
                              Text(Brand.name,
                                  style: TextStyle(
                                      fontSize: 48,
                                      fontWeight: FontWeight.w900,
                                      color: onOrange ? Colors.white : Brand.orange,
                                      fontFamily: Brand.font, fontFamilyFallback: Brand.fontFallback)),
                            ]),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Opacity(
                          opacity: slogan,
                          child: Transform.translate(
                            offset: Offset(0, 12 * (1 - slogan)),
                            child: const Text(Brand.slogan,
                                style: TextStyle(
                                    color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700, fontFamily: Brand.font, fontFamilyFallback: Brand.fontFallback)),
                          ),
                        ),
                      ]),
                    ),
                  ]),
                ),
              ),
            );
          },
        ),
      ),
    ]);
  }
}

/// A colour rising from the bottom with a curved top edge, until it covers the screen.
class _Wave extends CustomPainter {
  _Wave({required this.progress, required this.color, required this.tilt});
  final double progress;
  final Color color;
  final double tilt; // which side leads

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final h = size.height, w = size.width;
    final top = h * (1 - progress * 1.25); // overshoots so the curve leaves the screen
    final bend = h * 0.22 * math.sin(math.pi * progress.clamp(0.0, 1.0));
    final left = top + bend * tilt, right = top - bend * tilt;
    final path = Path()
      ..moveTo(0, h)
      ..lineTo(0, left)
      ..quadraticBezierTo(w * 0.45, (left + right) / 2 - bend * 0.9, w, right)
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_Wave old) => old.progress != progress;
}
