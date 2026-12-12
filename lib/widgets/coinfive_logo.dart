import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../utils/svg_path_parser.dart';
import 'coinfive_logo_data.dart';

/// Pre-parsed, viewBox-aligned vector geometry shared across all logo instances.
class _CompiledLogoGeometry {
  _CompiledLogoGeometry._({
    required this.shards,
    required this.completeOuter,
    required this.completeInner,
    required this.fivePath,
    required this.fiveCenter,
  });

  final List<_CompiledShard> shards;
  final Path completeOuter;
  final Path completeInner;
  final Path fivePath;
  final Offset fiveCenter;

  static _CompiledLogoGeometry? _cached;

  static _CompiledLogoGeometry get instance => _cached ??= _compile();

  static _CompiledLogoGeometry _compile() {
    // 1. Shards from parts.svg (translated into [0..134.776, 0..130.554])
    final shards = <_CompiledShard>[];
    for (var i = 0; i < kLogoShards.length; i++) {
      final spec = kLogoShards[i];
      final raw = parseSvgPath(spec.d);
      final shifted = raw.shift(const Offset(kPartsOffsetX, kPartsOffsetY));
      final bounds = shifted.getBounds();
      shards.add(
        _CompiledShard(
          path: shifted,
          centroid: bounds.center,
          isAccent: spec.isAccent,
        ),
      );
    }

    // 2. Complete outer + inner pentagon from complete.svg
    final outerRaw = parseSvgPath(kCompleteOuterPath);
    final outerMatrix = Float64List.fromList([
      kCompleteOuterScaleX, 0, 0, 0,
      0, kCompleteOuterScaleY, 0, 0,
      0, 0, 1, 0,
      kCompleteOuterOffsetX, kCompleteOuterOffsetY, 0, 1,
    ]);
    final completeOuter = outerRaw.transform(outerMatrix);

    final innerRaw = parseSvgPath(kCompleteInnerPath);
    final completeInner = innerRaw.shift(
      const Offset(kCompleteGroupOffsetX, kCompleteGroupOffsetY),
    );

    // 3. Dollar-5 from five.svg centered inside the violet inner pentagon
    final fiveRaw = parseSvgPath(kFivePath).shift(
      const Offset(kFiveOffsetX, kFiveOffsetY),
    );
    final innerBounds = completeInner.getBounds();
    // Place the '5' optically centered inside the inner pentagon
    final targetCenter = Offset(
      innerBounds.center.dx,
      innerBounds.top + innerBounds.height * 0.54,
    );
    final fiveBounds = fiveRaw.getBounds();
    final fiveScale = (innerBounds.height * 0.64) / fiveBounds.height;
    final fiveMatrix = Float64List.fromList([
      fiveScale, 0, 0, 0,
      0, fiveScale, 0, 0,
      0, 0, 1, 0,
      targetCenter.dx - fiveBounds.center.dx * fiveScale,
      targetCenter.dy - fiveBounds.center.dy * fiveScale,
      0, 1,
    ]);
    final fivePath = fiveRaw.transform(fiveMatrix);

    return _CompiledLogoGeometry._(
      shards: shards,
      completeOuter: completeOuter,
      completeInner: completeInner,
      fivePath: fivePath,
      fiveCenter: targetCenter,
    );
  }
}

class _CompiledShard {
  const _CompiledShard({
    required this.path,
    required this.centroid,
    required this.isAccent,
  });

  final Path path;
  final Offset centroid;
  final bool isAccent;
}

class _ShardMotion {
  const _ShardMotion({
    required this.offset,
    required this.rotation,
    required this.startScale,
    required this.delay,
    required this.endT,
  });

  final Offset offset;
  final double rotation;
  final double startScale;
  final double delay;
  final double endT;
}

/// Animated CoinFive Pentagon + Dollar-5 logo driven directly by the user's SVGs.
///
/// Sequence:
/// 1. 63 scattered, rotated, translucent shards implode into the pentagon.
/// 2. The seamless complete pentagon crossfades over the shards (zero seams).
/// 3. The dollar-'5' drops cleanly into the center of the violet inner pentagon.
class CoinFiveLogo extends StatefulWidget {
  const CoinFiveLogo({
    super.key,
    this.size = 112,
    this.animate = true,
    this.replayOnTap = false,
    this.duration = const Duration(milliseconds: 1750),
    this.useSvgColors = true,
  });

  final double size;
  final bool animate;
  final bool replayOnTap;
  final Duration duration;

  /// When true, uses the exact `#14F195` emerald and `#9945FF` violet from the SVGs.
  /// When false, adapts to the current [AppPalette] accent/violet.
  final bool useSvgColors;

  @override
  State<CoinFiveLogo> createState() => _CoinFiveLogoState();
}

class _CoinFiveLogoState extends State<CoinFiveLogo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late List<_ShardMotion> _motions;
  int _seed = 55;

  @override
  void initState() {
    super.initState();
    _motions = _generateMotions(_seed);
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
      value: widget.animate ? 0.0 : 1.0,
    );
    if (widget.animate) {
      _controller.forward();
    }
  }

  @override
  void didUpdateWidget(covariant CoinFiveLogo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate && !oldWidget.animate) {
      _controller.forward(from: 0.0);
    } else if (!widget.animate && oldWidget.animate) {
      _controller.value = 1.0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<_ShardMotion> _generateMotions(int seed) {
    final rng = Random(seed);
    final geom = _CompiledLogoGeometry.instance;
    const center = Offset(kLogoViewWidth / 2, kLogoViewHeight / 2);

    return [
      for (final shard in geom.shards)
        () {
          // Outward radial vector from pentagon center + organic angular jitter
          final delta = shard.centroid - center;
          final baseAngle = delta.distance > 0.5
              ? atan2(delta.dy, delta.dx)
              : rng.nextDouble() * pi * 2;
          final angle = baseAngle + (rng.nextDouble() - 0.5) * 0.95;
          final dist = 75.0 + rng.nextDouble() * 115.0;
          final spinDir = rng.nextBool() ? 1.0 : -1.0;
          final rotation = spinDir * (pi * 0.8 + rng.nextDouble() * pi * 1.6);
          final delay = rng.nextDouble() * 0.16;
          final endT = 0.54 + rng.nextDouble() * 0.14;

          return _ShardMotion(
            offset: Offset(cos(angle) * dist, sin(angle) * dist),
            rotation: rotation,
            startScale: 0.35 + rng.nextDouble() * 0.45,
            delay: delay,
            endT: endT,
          );
        }(),
    ];
  }

  void _replay() {
    setState(() {
      _seed += 17;
      _motions = _generateMotions(_seed);
    });
    _controller.forward(from: 0.0);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final accentColor = widget.useSvgColors ? const Color(0xFF14F195) : p.accent;
    final violetColor = widget.useSvgColors ? const Color(0xFF9945FF) : p.violet;
    final aspect = kLogoViewWidth / kLogoViewHeight;

    final painted = SizedBox(
      width: widget.size * aspect,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => CustomPaint(
          painter: _CoinFiveLogoPainter(
            progress: _controller.value,
            geometry: _CompiledLogoGeometry.instance,
            motions: _motions,
            accentColor: accentColor,
            violetColor: violetColor,
          ),
        ),
      ),
    );

    if (!widget.replayOnTap) return painted;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: _replay,
      child: Tooltip(
        message: 'Tap to replay logo animation',
        child: painted,
      ),
    );
  }
}

class _CoinFiveLogoPainter extends CustomPainter {
  const _CoinFiveLogoPainter({
    required this.progress,
    required this.geometry,
    required this.motions,
    required this.accentColor,
    required this.violetColor,
  });

  final double progress;
  final _CompiledLogoGeometry geometry;
  final List<_ShardMotion> motions;
  final Color accentColor;
  final Color violetColor;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = min(
      size.width / kLogoViewWidth,
      size.height / kLogoViewHeight,
    );
    final dx = (size.width - kLogoViewWidth * scale) / 2;
    final dy = (size.height - kLogoViewHeight * scale) / 2;

    canvas.save();
    canvas.translate(dx, dy);
    canvas.scale(scale, scale);

    // Phase 1: Imploding shards (visible until complete pentagon locks in)
    final shardsLayerAlpha = progress < 0.68
        ? 1.0
        : (1.0 - ((progress - 0.68) / 0.10).clamp(0.0, 1.0));

    if (shardsLayerAlpha > 0.001) {
      final paint = Paint()..style = PaintingStyle.fill;
      for (var i = 0; i < geometry.shards.length; i++) {
        final shard = geometry.shards[i];
        final m = motions[i];
        final rawT = ((progress - m.delay) / (m.endT - m.delay)).clamp(0.0, 1.0);
        if (rawT <= 0.0) continue;

        final ease = Curves.easeOutCubic.transform(rawT);
        final inv = 1.0 - ease;

        // Fade smoothly from transparent -> opaque as each shard implodes
        final shardOpacity =
            (rawT / 0.45).clamp(0.0, 1.0) * shardsLayerAlpha;
        if (shardOpacity <= 0.001) continue;

        final curOffset = m.offset * inv;
        final curAngle = m.rotation * inv;
        final curScale = m.startScale + (1.0 - m.startScale) * ease;

        final baseColor = shard.isAccent ? accentColor : violetColor;
        paint.color = baseColor.withValues(alpha: shardOpacity);

        canvas.save();
        canvas.translate(
          shard.centroid.dx + curOffset.dx,
          shard.centroid.dy + curOffset.dy,
        );
        if (curAngle.abs() > 0.0001) canvas.rotate(curAngle);
        if ((curScale - 1.0).abs() > 0.0001) canvas.scale(curScale, curScale);
        canvas.translate(-shard.centroid.dx, -shard.centroid.dy);
        canvas.drawPath(shard.path, paint);
        canvas.restore();
      }
    }

    // Phase 2: Complete seamless pentagon crossfade overwrite (eliminates seams)
    final completeAlpha = ((progress - 0.60) / 0.14).clamp(0.0, 1.0);
    if (completeAlpha > 0.001) {
      final outerPaint = Paint()
        ..style = PaintingStyle.fill
        ..color = accentColor.withValues(alpha: completeAlpha);
      final innerPaint = Paint()
        ..style = PaintingStyle.fill
        ..color = violetColor.withValues(alpha: completeAlpha);

      canvas.drawPath(geometry.completeOuter, outerPaint);
      canvas.drawPath(geometry.completeInner, innerPaint);
    }

    // Phase 3: Dollar-'5' drops cleanly into the center of the pentagon
    final fiveT = ((progress - 0.70) / 0.30).clamp(0.0, 1.0);
    if (fiveT > 0.001) {
      final dropEase = Curves.easeOutBack.transform(fiveT);
      final alphaEase = Curves.easeOut.transform((fiveT / 0.45).clamp(0.0, 1.0));
      final dropY = -26.0 * (1.0 - dropEase);
      final fiveScale = 1.32 - 0.32 * dropEase;

      final fivePaint = Paint()
        ..style = PaintingStyle.fill
        ..color = accentColor.withValues(alpha: alphaEase);

      canvas.save();
      canvas.translate(
        geometry.fiveCenter.dx,
        geometry.fiveCenter.dy + dropY,
      );
      canvas.scale(fiveScale, fiveScale);
      canvas.translate(-geometry.fiveCenter.dx, -geometry.fiveCenter.dy);
      canvas.drawPath(geometry.fivePath, fivePaint);
      canvas.restore();
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CoinFiveLogoPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.violetColor != violetColor;
  }
}
