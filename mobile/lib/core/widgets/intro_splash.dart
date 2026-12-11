import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_locale.dart';

// Opening screen drawn over the app on a cold start. The system splash is a
// plain brand colour; here the gradient blooms in while the stacked logo
// (mark over "Gia Ký · Giữ nếp nhà · Nối dòng họ") starts blown up to fill the
// screen and settles down into the middle, then everything fades away to
// the app already built underneath.

const _rose = Color(0xFFE8365D);
const _coral = Color(0xFFFF6F61);
const _gold = Color(0xFFF5B700);

/// Logo width once settled.
const _logoWidth = 168.0;

/// How big the logo starts, relative to its settled size.
const _startScale = 7.0;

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
    duration: const Duration(milliseconds: 2100),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.isAnimating || _c.isCompleted) return;
    // Reduced motion: logo already in place, short fade.
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.duration = const Duration(milliseconds: 500);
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
        builder: (context, child) {
          final t = _c.value;
          final bloom = _seg(t, 0, 0.35);
          // Zoom from full screen down to the middle, with a long soft
          // landing so it feels like settling rather than stopping.
          final zoom = _seg(t, 0, 0.62, Curves.easeOutQuart);
          final appear = _seg(t, 0, 0.22);
          final out = _seg(t, 0.84, 1, Curves.easeInCubic);
          final scale = _startScale + (1 - _startScale) * zoom;

          return IgnorePointer(
            ignoring: out > 0.5,
            child: Opacity(
              opacity: 1 - out,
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
                    _Glow(dx: -0.55 + 0.15 * t, dy: -0.45 + 0.1 * t, size: 320, opacity: 0.14 * bloom),
                    _Glow(dx: 0.6 - 0.12 * t, dy: 0.55 - 0.1 * t, size: 280, opacity: 0.12 * bloom),
                    Opacity(
                      // Faint while it covers the screen, solid once small.
                      opacity: 0.25 + 0.75 * appear,
                      child: Transform.scale(
                        scale: scale * (1 + 0.04 * out),
                        child: child,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
        child: Semantics(
          label: context.l10n.onboardingAppLabel,
          child: Image.asset(
            'assets/brand/giaky_intro_lockup.png',
            width: _logoWidth,
            filterQuality: FilterQuality.medium,
          ),
        ),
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
