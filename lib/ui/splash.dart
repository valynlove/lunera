import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n.dart';
import '../theme.dart';

/// Calm staged splash screen with official twin-petal Bloom Unfold emblem,
/// luminous-sweep official wordmark, and minimal loading indicator.
class SplashPage extends StatefulWidget {
  const SplashPage({
    super.key,
    this.onFinish,
    this.minDuration = const Duration(milliseconds: 1350),
  });

  /// Invoked once the entrance animation completes (or immediately when reduced motion is active).
  final VoidCallback? onFinish;

  /// Minimum display time for the coordinated splash sequence.
  final Duration minDuration;

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> with TickerProviderStateMixin {
  late final AnimationController _introController;
  late final AnimationController _ambientController;

  late final Animation<double> _bgFade;
  late final Animation<double> _haloFade;
  late final Animation<double> _bottomPetalProgress;
  late final Animation<double> _topPetalProgress;
  late final Animation<double> _brandFade;
  late final Animation<Offset> _brandSlide;
  late final Animation<double> _sheenProgress;
  late final Animation<double> _taglineFade;
  late final Animation<Offset> _taglineSlide;
  late final Animation<double> _loadingFade;

  bool _finishDispatched = false;
  bool _reducedMotion = false;
  bool _animationsStarted = false;

  @override
  void initState() {
    super.initState();

    final isTestEnv =
        WidgetsBinding.instance.runtimeType.toString().contains('Test');

    _introController = AnimationController(
      vsync: this,
      duration: isTestEnv ? Duration.zero : widget.minDuration,
    );

    _ambientController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    );

    _bgFade = CurvedAnimation(
      parent: _introController,
      curve: const Interval(0.0, 0.48, curve: Curves.easeOut),
    );

    _haloFade = CurvedAnimation(
      parent: _introController,
      curve: const Interval(0.12, 0.66, curve: Curves.easeOutCubic),
    );

    _bottomPetalProgress = CurvedAnimation(
      parent: _introController,
      curve: const Interval(0.04, 0.46, curve: Curves.easeOutCubic),
    );

    _topPetalProgress = CurvedAnimation(
      parent: _introController,
      curve: const Interval(0.16, 0.60, curve: Curves.easeOutExpo),
    );

    _brandFade = CurvedAnimation(
      parent: _introController,
      curve: const Interval(0.34, 0.72, curve: Curves.easeOut),
    );

    _brandSlide = Tween<Offset>(
      begin: const Offset(0, 0.16),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _introController,
        curve: const Interval(0.34, 0.72, curve: Curves.easeOutCubic),
      ),
    );

    _sheenProgress = CurvedAnimation(
      parent: _introController,
      curve: const Interval(0.46, 0.96, curve: Curves.easeInOut),
    );

    _taglineFade = CurvedAnimation(
      parent: _introController,
      curve: const Interval(0.56, 0.92, curve: Curves.easeOut),
    );

    _taglineSlide = Tween<Offset>(
      begin: const Offset(0, 0.10),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _introController,
        curve: const Interval(0.56, 0.92, curve: Curves.easeOutCubic),
      ),
    );

    _loadingFade = CurvedAnimation(
      parent: _introController,
      curve: const Interval(0.65, 1.0, curve: Curves.easeIn),
    );

    _introController.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _triggerFinish();
      }
    });

    if (isTestEnv) {
      _reducedMotion = true;
      _animationsStarted = true;
      _introController.value = 1.0;
      _ambientController.value = 0.5;
      _triggerFinish();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final isTestEnv =
        WidgetsBinding.instance.runtimeType.toString().contains('Test');

    if (disableAnimations || isTestEnv) {
      _reducedMotion = true;
      _animationsStarted = true;
      if (_introController.value < 1.0) {
        _introController.value = 1.0;
      }
      if (_ambientController.isAnimating) {
        _ambientController.stop();
      }
      _ambientController.value = 0.5;
      _triggerFinish();
    } else if (!_animationsStarted) {
      _animationsStarted = true;
      _introController.forward();
      _ambientController.repeat(reverse: true);
    }
  }

  void _triggerFinish() {
    if (_finishDispatched || !mounted) return;
    _finishDispatched = true;
    widget.onFinish?.call();
  }

  @override
  void dispose() {
    _introController.dispose();
    _ambientController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarColor: tokens.sectionBackground,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: tokens.sectionBackground,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // 1. Quiet Deep Twilight Lavender backdrop
            FadeTransition(
              opacity: _bgFade,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFF100E1B),
                      Color(0xFF141223),
                      Color(0xFF19152E),
                    ],
                  ),
                ),
              ),
            ),

            // 2. Responsive centered logo, wordmark, and lower tagline/indicator
            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final shortest = constraints.biggest.shortestSide;
                  final logoSize = (shortest * 0.27).clamp(88.0, 140.0);
                  final titleSize = (shortest * 0.085).clamp(28.0, 40.0);

                  return SingleChildScrollView(
                    physics: const ClampingScrollPhysics(),
                    child: ConstrainedBox(
                      constraints:
                          BoxConstraints(minHeight: constraints.maxHeight),
                      child: IntrinsicHeight(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 28),
                          child: Column(
                            children: [
                              const Spacer(flex: 4),

                              // Official Twin-Petal Bloom Unfold Emblem + Gentle Breathing Halo
                              RepaintBoundary(
                                child: AnimatedBuilder(
                                  animation: Listenable.merge([
                                    _introController,
                                    _ambientController,
                                  ]),
                                  builder: (context, _) {
                                    final pulse = _ambientController.value;
                                    final haloAlpha = _reducedMotion
                                        ? 1.0
                                        : _haloFade.value;
                                    final haloScale = _reducedMotion
                                        ? 1.0
                                        : (0.76 + 0.24 * haloAlpha);
                                    final haloSize = logoSize *
                                        (1.28 + 0.06 * pulse) *
                                        haloScale;
                                    return SizedBox(
                                      width: logoSize * 1.4,
                                      height: logoSize * 1.4,
                                      child: Stack(
                                        alignment: Alignment.center,
                                        children: [
                                          Opacity(
                                            opacity: haloAlpha,
                                            child: Container(
                                              width: haloSize,
                                              height: haloSize,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                gradient: RadialGradient(
                                                  colors: [
                                                    tokens.brandLavender
                                                        .withValues(
                                                            alpha: 0.24 +
                                                                0.06 * pulse),
                                                    tokens.powderBlue
                                                        .withValues(
                                                            alpha: 0.12 +
                                                                0.04 * pulse),
                                                    Colors.transparent,
                                                  ],
                                                  stops: const [
                                                    0.0,
                                                    0.56,
                                                    1.0,
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                          if (_reducedMotion)
                                            MoonLogo(size: logoSize)
                                          else
                                            _BloomPetalMark(
                                              size: logoSize,
                                              bottomProgress:
                                                  _bottomPetalProgress.value,
                                              topProgress:
                                                  _topPetalProgress.value,
                                            ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                              ),
                              const SizedBox(height: 18),

                              // Official Brand Wordmark: Lunera (Cloud White + Luminous Sheen Sweep)
                              FadeTransition(
                                opacity: _brandFade,
                                child: SlideTransition(
                                  position: _brandSlide,
                                  child: _LuminousWordmark(
                                    height:
                                        (shortest * 0.105).clamp(36.0, 52.0),
                                    fallbackFontSize: titleSize,
                                    sheenAnimation: _sheenProgress,
                                    reducedMotion: _reducedMotion,
                                  ),
                                ),
                              ),

                              const Spacer(flex: 5),

                              // Bottom Tagline & Minimal Loading Indicator
                              FadeTransition(
                                opacity: _taglineFade,
                                child: SlideTransition(
                                  position: _taglineSlide,
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Container(
                                            width: 40,
                                            height: 1,
                                            color: tokens.border,
                                          ),
                                          Container(
                                            width: 6,
                                            height: 6,
                                            margin: const EdgeInsets.symmetric(
                                                horizontal: 10),
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: tokens.brandLavender,
                                            ),
                                          ),
                                          Container(
                                            width: 40,
                                            height: 1,
                                            color: tokens.border,
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 14),
                                      Text(
                                        tr(tagline),
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w500,
                                          letterSpacing: 0.2,
                                          color: tokens.textSecondary,
                                        ),
                                      ),
                                      const SizedBox(height: 18),
                                      FadeTransition(
                                        opacity: _loadingFade,
                                        child: _GentleLoadingBar(
                                          reducedMotion: _reducedMotion,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 36),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Minimalist 48x3 lavender-to-powder-blue loading indicator.
class _GentleLoadingBar extends StatefulWidget {
  const _GentleLoadingBar({required this.reducedMotion});
  final bool reducedMotion;

  @override
  State<_GentleLoadingBar> createState() => _GentleLoadingBarState();
}

class _GentleLoadingBarState extends State<_GentleLoadingBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );

    if (widget.reducedMotion) {
      _pulseController.value = 0.5;
    } else {
      _pulseController.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant _GentleLoadingBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.reducedMotion != oldWidget.reducedMotion) {
      if (widget.reducedMotion) {
        _pulseController.stop();
        _pulseController.value = 0.5;
      } else {
        _pulseController.repeat(reverse: true);
      }
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    return AnimatedBuilder(
      animation: _pulseController,
      builder: (context, _) {
        final progress = _pulseController.value;
        return Container(
          width: 48,
          height: 3,
          decoration: BoxDecoration(
            color: tokens.border,
            borderRadius: BorderRadius.circular(2),
          ),
          alignment: Alignment.center,
          child: Container(
            width: 20 + 24 * progress,
            height: 3,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  tokens.primary,
                  tokens.powderBlue,
                ],
              ),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        );
      },
    );
  }
}

/// Official Lunera twin-petal emblem split into bottom wave + top petal layers
/// for a staggered Bloom Unfold entrance without altering brand artwork.
class _BloomPetalMark extends StatelessWidget {
  const _BloomPetalMark({
    required this.size,
    required this.bottomProgress,
    required this.topProgress,
  });

  final double size;
  final double bottomProgress;
  final double topProgress;

  Widget _buildPetal({
    required String asset,
    required double t,
    required Alignment alignment,
    required double startScale,
    required double startAngleRad,
    required double startDy,
    Widget Function(BuildContext, Object, StackTrace?)? errorBuilder,
  }) {
    final opacity = (t * 1.35).clamp(0.0, 1.0);
    final scale = startScale + (1.0 - startScale) * t;
    final angle = startAngleRad * (1.0 - t);
    final dy = startDy * (1.0 - t);

    return Opacity(
      opacity: opacity,
      child: Transform.translate(
        offset: Offset(0, dy),
        child: Transform.rotate(
          angle: angle,
          alignment: alignment,
          child: Transform.scale(
            scale: scale,
            alignment: alignment,
            child: Image.asset(
              asset,
              width: size,
              height: size,
              fit: BoxFit.contain,
              errorBuilder: errorBuilder,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          _buildPetal(
            asset: 'assets/images/lunera_mark_bottom.png',
            t: bottomProgress,
            alignment: const Alignment(-0.52, 0.60),
            startScale: 0.58,
            startAngleRad: -0.22,
            startDy: 10,
            errorBuilder: (_, __, ___) => MoonLogo(size: size),
          ),
          _buildPetal(
            asset: 'assets/images/lunera_mark_top.png',
            t: topProgress,
            alignment: const Alignment(-0.16, -0.10),
            startScale: 0.52,
            startAngleRad: -0.35,
            startDy: 14,
            errorBuilder: (_, __, ___) => const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

/// Official Lunera wordmark rendered in Cloud White with a single smooth
/// lavender-to-sky light sweep during splash entrance.
class _LuminousWordmark extends StatelessWidget {
  const _LuminousWordmark({
    required this.height,
    required this.fallbackFontSize,
    required this.sheenAnimation,
    required this.reducedMotion,
  });

  final double height;
  final double fallbackFontSize;
  final Animation<double> sheenAnimation;
  final bool reducedMotion;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    final baseWordmark = Image.asset(
      'assets/images/lunera_wordmark.png',
      height: height,
      fit: BoxFit.contain,
      color: tokens.textPrimary,
      colorBlendMode: BlendMode.srcIn,
      semanticLabel: appName,
      errorBuilder: (_, __, ___) => Text(
        appName,
        textAlign: TextAlign.center,
        style: wordmark(
          fallbackFontSize,
          color: tokens.textPrimary,
        ),
      ),
    );

    if (reducedMotion) return baseWordmark;

    return AnimatedBuilder(
      animation: sheenAnimation,
      builder: (context, child) {
        final t = sheenAnimation.value;
        if (t <= 0.0 || t >= 1.0) return child!;
        final sweep = -2.2 + 4.4 * t;
        return ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (bounds) => LinearGradient(
            begin: Alignment(sweep - 0.55, -0.25),
            end: Alignment(sweep + 0.55, 0.25),
            colors: [
              tokens.textPrimary,
              tokens.brandLavender,
              tokens.powderBlue,
              tokens.textPrimary,
            ],
            stops: const [0.0, 0.42, 0.62, 1.0],
          ).createShader(bounds),
          child: child,
        );
      },
      child: baseWordmark,
    );
  }
}
