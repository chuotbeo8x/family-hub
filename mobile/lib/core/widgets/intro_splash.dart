import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

// Opening screen drawn over the app on a cold start. It picks up where the
// system splash leaves off (flat coral, white mark in the middle), blooms
// into the brand gradient, sends out a soft ring, lifts the mark and shows
// the name, then fades away to reveal the app already built underneath.

const _rose = Color(0xFFE8365D);
const _coral = Color(0xFFFF6F61);
const _gold = Color(0xFFF5B700);

/// Mark width on the system splash (80dp), so the hand-off does not jump.
const _markWidth = 80.0;

class IntroSplash extends StatefulWidget {
  final VoidCallback onDone;
  const IntroSplash({super.key, required this.onDone});

  @override
  State<IntroSplash> createState() => _IntroSplashState();
}

class _IntroSplashState extends State<IntroSplash>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.isAnimating || _c.isCompleted) return;
    // Reduced motion: just a short fade.
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.duration = const Duration(milliseconds: 400);
      _c.value = 0.8;
    }
    _c.forward().whenComplete(widget.onDone);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// Progress of [t] inside the window [a]..[b], eased.
  double _seg(double t, double a, double b, [Curve curve = Curves.easeOutCubic]) =>
      curve.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: _coral,
      ),
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value;
          final bloom = _seg(t, 0, 0.3);
          final pop = _seg(t, 0.02, 0.28, Curves.easeOutBack);
          final lift = _seg(t, 0.28, 0.55);
          final name = _seg(t, 0.38, 0.62);
          final out = _seg(t, 0.82, 1, Curves.easeInCubic);
          final ring = _seg(t, 0.08, 0.6, Curves.easeOut);

          final markScale = (1 + 0.1 * math.sin(pop * math.pi)) * (1 - 0.1 * lift);
          return IgnorePointer(
            ignoring: out > 0.5,
            child: Opacity(
              opacity: 1 - out,
              child: Transform.scale(
                scale: 1 + 0.04 * out,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color.lerp(_coral, _rose, bloom)!,
                        _coral,
                        Color.lerp(_coral, _gold, bloom)!,
                      ],
                      stops: const [0, 0.55, 1],
                    ),
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // Two soft lights drifting slowly behind.
                      _Glow(
                        dx: -0.55 + 0.15 * t,
                        dy: -0.45 + 0.1 * t,
                        size: 320,
                        opacity: 0.14 * bloom,
                      ),
                      _Glow(
                        dx: 0.6 - 0.12 * t,
                        dy: 0.55 - 0.1 * t,
                        size: 280,
                        opacity: 0.12 * bloom,
                      ),
                      // Ripple ring from the mark.
                      if (ring > 0 && ring < 1)
                        Transform.translate(
                          offset: Offset(0, -36 * lift),
                          child: Container(
                            width: _markWidth + 220 * ring,
                            height: _markWidth + 220 * ring,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.45 * (1 - ring)),
                                width: 2,
                              ),
                            ),
                          ),
                        ),
                      Transform.translate(
                        offset: Offset(0, -36 * lift),
                        child: Transform.scale(
                          scale: markScale,
                          child: Image.asset(
                            'assets/brand/giaky_intro_mark.png',
                            width: _markWidth,
                            filterQuality: FilterQuality.medium,
                          ),
                        ),
                      ),
                      Transform.translate(
                        offset: Offset(0, 56 + 14 * (1 - name)),
                        child: Opacity(
                          opacity: name,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Image.asset('assets/brand/giaky_wordmark_white.png',
                                  height: 42),
                              const SizedBox(height: 8),
                              Text(
                                'Gìn giữ nếp nhà',
                                style: TextStyle(
                                  fontFamily: AppTheme.fontFamily,
                                  color: Colors.white.withValues(alpha: 0.9),
                                  fontSize: 15,
                                  fontWeight: FontWeight.w500,
                                  letterSpacing: 0.3,
                                  decoration: TextDecoration.none,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Glow extends StatelessWidget {
  final double dx, dy, size, opacity;
  const _Glow({required this.dx, required this.dy, required this.size, required this.opacity});

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment(dx, dy),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(colors: [
              Colors.white.withValues(alpha: opacity),
              Colors.white.withValues(alpha: 0),
            ]),
          ),
        ),
      );
}
