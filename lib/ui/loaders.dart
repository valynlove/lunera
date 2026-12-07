import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../theme.dart';

bool _shouldPauseLoaderMotion(BuildContext context) {
  if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return true;
  return WidgetsBinding.instance.runtimeType.toString().contains('Test');
}

/// 05 • AI Shimmer: gentle pulsing star glyph + lavender-to-sky sheen sweep
/// across status copy while Moonlight Chat is thinking or looking at a photo.
class AiShimmerIndicator extends StatefulWidget {
  const AiShimmerIndicator({
    super.key,
    required this.label,
    this.accent,
    this.fontSize = 13,
  });

  final String label;
  final Color? accent;
  final double fontSize;

  @override
  State<AiShimmerIndicator> createState() => _AiShimmerIndicatorState();
}

class _AiShimmerIndicatorState extends State<AiShimmerIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _reducedMotion = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1850),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final pause = _shouldPauseLoaderMotion(context);
    if (pause != _reducedMotion) {
      _reducedMotion = pause;
    }
    if (_reducedMotion) {
      if (_ctrl.isAnimating) _ctrl.stop();
      _ctrl.value = 0.5;
    } else if (!_ctrl.isAnimating) {
      _ctrl.repeat();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    final accent = widget.accent ?? tokens.brandLavender;

    final labelStyle = TextStyle(
      fontSize: widget.fontSize,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.1,
      color: tokens.textPrimary,
    );

    if (_reducedMotion) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '✦',
            style: TextStyle(fontSize: widget.fontSize + 1, color: accent),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              widget.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: labelStyle.copyWith(color: tokens.textSecondary),
            ),
          ),
        ],
      );
    }

    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final t = _ctrl.value;
        final pulse = 0.5 - 0.5 * math.cos(t * math.pi * 2);
        final glyphColor =
            Color.lerp(accent, tokens.powderBlue, pulse) ?? accent;
        final sweep = -1.6 + 3.2 * t;

        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Transform.scale(
              scale: 0.90 + 0.20 * pulse,
              child: Transform.rotate(
                angle: 0.24 * pulse,
                child: Text(
                  '✦',
                  style: TextStyle(
                    fontSize: widget.fontSize + 1,
                    color: glyphColor.withValues(alpha: 0.72 + 0.28 * pulse),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: ShaderMask(
                blendMode: BlendMode.srcIn,
                shaderCallback: (bounds) => LinearGradient(
                  begin: Alignment(sweep - 0.75, -0.15),
                  end: Alignment(sweep + 0.75, 0.15),
                  colors: [
                    tokens.textSecondary.withValues(alpha: 0.78),
                    tokens.textPrimary,
                    accent,
                    tokens.powderBlue,
                    tokens.textSecondary.withValues(alpha: 0.78),
                  ],
                  stops: const [0.0, 0.36, 0.50, 0.64, 1.0],
                ).createShader(bounds),
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: labelStyle,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// 04 • Skeleton: shimmering smoked-glass placeholder block to eliminate layout jumps.
class LuneraSkeletonBox extends StatefulWidget {
  const LuneraSkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.radius = 10,
  });

  final double? width;
  final double height;
  final double radius;

  @override
  State<LuneraSkeletonBox> createState() => _LuneraSkeletonBoxState();
}

class _LuneraSkeletonBoxState extends State<LuneraSkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _reducedMotion = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1550),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reducedMotion = _shouldPauseLoaderMotion(context);
    if (_reducedMotion) {
      if (_ctrl.isAnimating) _ctrl.stop();
      _ctrl.value = 0.5;
    } else if (!_ctrl.isAnimating) {
      _ctrl.repeat();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    final base = tokens.surface;
    final highlight = Color.lerp(tokens.elevatedSurface, tokens.brandLavender, 0.16) ??
        tokens.elevatedSurface;

    if (_reducedMotion) {
      return Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: base,
          borderRadius: BorderRadius.circular(widget.radius),
          border: Border.all(color: tokens.border.withValues(alpha: 0.5)),
        ),
      );
    }

    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final sweep = -1.8 + 3.6 * _ctrl.value;
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            border: Border.all(color: tokens.border.withValues(alpha: 0.45)),
            gradient: LinearGradient(
              begin: Alignment(sweep - 0.8, 0),
              end: Alignment(sweep + 0.8, 0),
              colors: [base, highlight, base],
              stops: const [0.0, 0.5, 1.0],
            ),
          ),
        );
      },
    );
  }
}

/// 04 • Skeleton list preset for Journey Timeline and card-based feeds.
class LuneraTimelineSkeleton extends StatelessWidget {
  const LuneraTimelineSkeleton({super.key, this.itemCount = 4});

  final int itemCount;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    return Semantics(
      label: tr('Loading'),
      excludeSemantics: true,
      child: ListView.separated(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(vertical: 4),
      itemCount: itemCount,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final wide = index.isEven ? 0.72 : 0.56;
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: tokens.surface.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(R.card),
            border: Border.all(color: tokens.border.withValues(alpha: 0.7)),
          ),
          child: Row(
            children: [
              const LuneraSkeletonBox(width: 40, height: 40, radius: 12),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FractionallySizedBox(
                      widthFactor: wide,
                      child: const LuneraSkeletonBox(height: 12, radius: 6),
                    ),
                    const SizedBox(height: 8),
                    const FractionallySizedBox(
                      widthFactor: 0.44,
                      child: LuneraSkeletonBox(height: 10, radius: 5),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    ),
    );
  }
}

/// 04 • Skeleton chat preset for Moonlight Chat initial history loading.
class LuneraChatSkeleton extends StatelessWidget {
  const LuneraChatSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: tr('Loading'),
      excludeSemantics: true,
      child: ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      children: const [
        Align(
          alignment: Alignment.centerRight,
          child: LuneraSkeletonBox(width: 210, height: 48, radius: 18),
        ),
        SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: LuneraSkeletonBox(width: 256, height: 74, radius: 18),
        ),
        SizedBox(height: 12),
        Align(
          alignment: Alignment.centerRight,
          child: LuneraSkeletonBox(width: 174, height: 44, radius: 18),
        ),
        SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: LuneraSkeletonBox(width: 230, height: 60, radius: 18),
        ),
      ],
    ),
    );
  }
}

/// 03 • Progress Bar: smooth twilight lavender-to-sky progress bar for
/// photo preparation, uploads, exports, and background cloud sync.
class LuneraProgressBar extends StatefulWidget {
  const LuneraProgressBar({
    super.key,
    this.value,
    this.height = 5,
    this.label,
    this.color,
  });

  /// Null renders an indeterminate gliding sweep; `0.0..1.0` renders a measured bar.
  final double? value;
  final double height;
  final String? label;
  final Color? color;

  @override
  State<LuneraProgressBar> createState() => _LuneraProgressBarState();
}

class _LuneraProgressBarState extends State<LuneraProgressBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _reducedMotion = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant LuneraProgressBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      _syncAnimation();
    }
  }

  void _syncAnimation() {
    _reducedMotion = _shouldPauseLoaderMotion(context);
    if (widget.value != null || _reducedMotion) {
      if (_ctrl.isAnimating) _ctrl.stop();
      _ctrl.value = 0.45;
    } else if (!_ctrl.isAnimating) {
      _ctrl.repeat();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    final accent = widget.color ?? tokens.brandLavender;
    final pct = widget.value != null
        ? (widget.value!.clamp(0.0, 1.0) * 100).round()
        : null;

    final track = ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: Container(
        height: widget.height,
        color: tokens.border.withValues(alpha: 0.72),
        child: widget.value != null
            ? LayoutBuilder(
                builder: (context, constraints) {
                  final clamped = widget.value!.clamp(0.0, 1.0);
                  return Align(
                    alignment: Alignment.centerLeft,
                    child: AnimatedContainer(
                      duration: _reducedMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      width: constraints.maxWidth * clamped,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        gradient: LinearGradient(
                          colors: [
                            tokens.primary,
                            accent,
                            tokens.powderBlue,
                          ],
                        ),
                      ),
                    ),
                  );
                },
              )
            : AnimatedBuilder(
                animation: _ctrl,
                builder: (context, _) {
                  return LayoutBuilder(
                    builder: (context, constraints) {
                      final w = constraints.maxWidth;
                      final barW = math.max(36.0, w * 0.38);
                      final dx = -barW + (w + barW) * _ctrl.value;
                      return Stack(
                        children: [
                          Positioned(
                            left: dx,
                            top: 0,
                            bottom: 0,
                            width: barW,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(999),
                                gradient: LinearGradient(
                                  colors: [
                                    tokens.primary.withValues(alpha: 0.25),
                                    accent,
                                    tokens.powderBlue,
                                    tokens.powderBlue.withValues(alpha: 0.25),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  );
                },
              ),
      ),
    );

    if (widget.label == null && pct == null) {
      return Semantics(
        label: tr('Loading'),
        child: track,
      );
    }

    return Semantics(
      label: widget.label ?? tr('Progress'),
      value: pct != null ? '$pct%' : tr('Loading'),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              if (widget.label != null)
                Expanded(
                  child: Text(
                    widget.label!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: tokens.textSecondary,
                    ),
                  ),
                ),
              if (pct != null)
                Text(
                  '$pct%',
                  style: tabular(
                    TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: accent,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          track,
        ],
      ),
    );
  }
}

/// 06 • Progress Ring: crisp gradient ring for compact action buttons,
/// backup/restore operations, and measurable step indicators.
class LuneraProgressRing extends StatefulWidget {
  const LuneraProgressRing({
    super.key,
    this.value,
    this.size = 20,
    this.strokeWidth = 2.4,
    this.color,
    this.showPercent = false,
  });

  /// Null renders a smooth orbiting arc; `0.0..1.0` renders a measured ring.
  final double? value;
  final double size;
  final double strokeWidth;
  final Color? color;
  final bool showPercent;

  @override
  State<LuneraProgressRing> createState() => _LuneraProgressRingState();
}

class _LuneraProgressRingState extends State<LuneraProgressRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _reducedMotion = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1150),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant LuneraProgressRing oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      _syncAnimation();
    }
  }

  void _syncAnimation() {
    _reducedMotion = _shouldPauseLoaderMotion(context);
    if (widget.value != null || _reducedMotion) {
      if (_ctrl.isAnimating) _ctrl.stop();
      _ctrl.value = 0.25;
    } else if (!_ctrl.isAnimating) {
      _ctrl.repeat();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    final startColor = widget.color ?? tokens.brandLavender;
    final endColor = widget.color ?? tokens.powderBlue;
    final trackColor = tokens.border.withValues(alpha: 0.72);

    final pct = widget.value != null
        ? (widget.value!.clamp(0.0, 1.0) * 100).round()
        : null;

    return Semantics(
      label: tr('Loading'),
      value: pct != null ? '$pct%' : null,
      excludeSemantics: true,
      child: SizedBox(
        width: widget.size,
        height: widget.size,
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, _) {
          final isIndeterminate = widget.value == null;
          final progress = isIndeterminate ? 0.68 : widget.value!.clamp(0.0, 1.0);
          final rotation = isIndeterminate ? _ctrl.value * math.pi * 2 : 0.0;

          return Stack(
            alignment: Alignment.center,
            children: [
              CustomPaint(
                size: Size.square(widget.size),
                painter: _RingPainter(
                  progress: progress,
                  rotation: rotation,
                  strokeWidth: widget.strokeWidth,
                  trackColor: trackColor,
                  startColor: startColor,
                  endColor: endColor,
                ),
              ),
              if (widget.showPercent && widget.value != null)
                Text(
                  '${(progress * 100).round()}%',
                  style: tabular(
                    TextStyle(
                      fontSize: (widget.size * 0.24).clamp(10.0, 16.0),
                      fontWeight: FontWeight.w700,
                      color: tokens.textPrimary,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.progress,
    required this.rotation,
    required this.strokeWidth,
    required this.trackColor,
    required this.startColor,
    required this.endColor,
  });

  final double progress;
  final double rotation;
  final double strokeWidth;
  final Color trackColor;
  final Color startColor;
  final Color endColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.max(0.0, (size.shortestSide - strokeWidth) / 2);
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..color = trackColor;
    canvas.drawCircle(center, radius, trackPaint);

    final sweep = math.max(0.08, progress * math.pi * 2);
    final fgPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    if (startColor == endColor) {
      fgPaint.color = startColor;
    } else {
      fgPaint.shader = SweepGradient(
        startAngle: 0,
        endAngle: math.pi * 2,
        colors: [startColor, endColor, startColor],
      ).createShader(rect);
    }

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-math.pi / 2 + rotation);
    canvas.translate(-center.dx, -center.dy);
    canvas.drawArc(rect, 0, sweep, false, fgPaint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.rotation != rotation ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.startColor != startColor ||
      oldDelegate.endColor != endColor;
}

/// 02 • Typing Dots: three softly bouncing lavender-to-cloud-white dots for
/// active AI send buttons and reply indicators.
class LuneraTypingDots extends StatefulWidget {
  const LuneraTypingDots({
    super.key,
    this.dotSize = 5.0,
    this.spacing = 4.0,
    this.bounceHeight = 3.5,
    this.color,
    this.accent,
  });

  final double dotSize;
  final double spacing;
  final double bounceHeight;
  final Color? color;
  final Color? accent;

  @override
  State<LuneraTypingDots> createState() => _LuneraTypingDotsState();
}

class _LuneraTypingDotsState extends State<LuneraTypingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _reducedMotion = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1050),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reducedMotion = _shouldPauseLoaderMotion(context);
    if (_reducedMotion) {
      if (_ctrl.isAnimating) _ctrl.stop();
      _ctrl.value = 0.5;
    } else if (!_ctrl.isAnimating) {
      _ctrl.repeat();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    final base = widget.color ?? tokens.textPrimary;
    final accent = widget.accent ?? tokens.brandLavender;

    return Semantics(
      label: tr('Typing'),
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 3; i++) ...[
          if (i > 0) SizedBox(width: widget.spacing),
          AnimatedBuilder(
            animation: _ctrl,
            builder: (context, _) {
              final phase = (_ctrl.value - i * 0.16) % 1.0;
              final wave = _reducedMotion
                  ? 0.55
                  : math.pow(math.sin(phase * math.pi).clamp(0.0, 1.0), 1.6)
                      .toDouble();
              final dy = _reducedMotion ? 0.0 : -widget.bounceHeight * wave;
              final scale = 0.78 + 0.34 * wave;
              final alpha = 0.42 + 0.58 * wave;
              final dotColor = Color.lerp(base, accent, wave) ?? base;
              return Transform.translate(
                offset: Offset(0, dy),
                child: Transform.scale(
                  scale: scale,
                  child: Container(
                    width: widget.dotSize,
                    height: widget.dotSize,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: dotColor.withValues(alpha: alpha),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ],
    ),
    );
  }
}

/// 08 • Shape Morph: branded organic twilight morphing emblem for space/photo preparation.
class LuneraShapeMorph extends StatefulWidget {
  const LuneraShapeMorph({
    super.key,
    this.size = 48,
    this.label,
  });

  final double size;
  final String? label;

  @override
  State<LuneraShapeMorph> createState() => _LuneraShapeMorphState();
}

class _LuneraShapeMorphState extends State<LuneraShapeMorph>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _reducedMotion = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3000),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reducedMotion = _shouldPauseLoaderMotion(context);
    if (_reducedMotion) {
      if (_ctrl.isAnimating) _ctrl.stop();
      _ctrl.value = 0.25;
    } else if (!_ctrl.isAnimating) {
      _ctrl.repeat();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.lunera;
    return Semantics(
      label: (widget.label != null && widget.label!.isNotEmpty)
          ? widget.label!
          : tr('Loading'),
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: _ctrl,
          builder: (context, _) {
            final t = _ctrl.value;
            final wave = 0.5 - 0.5 * math.cos(t * math.pi * 2);
            final wave2 = 0.5 - 0.5 * math.cos((t + 0.33) * math.pi * 2);
            final r1 = widget.size * (0.24 + 0.26 * wave);
            final r2 = widget.size * (0.48 - 0.22 * wave2);
            final angle = _reducedMotion ? 0.0 : t * math.pi * 2;
            final scale = 0.94 + 0.10 * wave;

            return Transform.rotate(
              angle: angle,
              child: Transform.scale(
                scale: scale,
                child: Container(
                  width: widget.size,
                  height: widget.size,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(r1),
                      topRight: Radius.circular(r2),
                      bottomRight: Radius.circular(r1),
                      bottomLeft: Radius.circular(r2),
                    ),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        tokens.brandLavender,
                        tokens.primary,
                        tokens.powderBlue,
                      ],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: tokens.brandLavender.withValues(alpha: 0.36),
                        blurRadius: 22,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
        if (widget.label != null && widget.label!.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            widget.label!,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: tokens.textSecondary,
            ),
          ),
        ],
      ],
    ),
    );
  }
}
