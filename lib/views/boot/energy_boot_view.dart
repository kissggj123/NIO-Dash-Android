// 启动动画「能量充能」（对应 iOS 版 NIOEnergyBootView）
// 电池环 0→100% 充能 + 数字滚动 + 完成瞬间粒子爆发 + 主题联动

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/anime_theme_token.dart';

class EnergyBootView extends StatefulWidget {
  final VoidCallback onDone;
  const EnergyBootView({super.key, required this.onDone});

  @override
  State<EnergyBootView> createState() => _EnergyBootViewState();
}

class _EnergyBootViewState extends State<EnergyBootView> with SingleTickerProviderStateMixin {
  late final AnimationController _ctl;
  late final Animation<double> _progress;
  late final Animation<double> _fadeOut;

  @override
  void initState() {
    super.initState();
    _ctl = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200));
    _progress = CurvedAnimation(parent: _ctl, curve: const Interval(0.0, 0.8, curve: Curves.easeOutCubic));
    _fadeOut = CurvedAnimation(parent: _ctl, curve: const Interval(0.85, 1.0, curve: Curves.easeIn));
    _ctl.forward().whenComplete(widget.onDone);
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final paint = nioPaint;
    return AnimatedBuilder(
      animation: _ctl,
      builder: (context, _) {
        final p = _progress.value;
        final soc = (p * 100).round();
        return Scaffold(
          backgroundColor: paint.background,
          body: Opacity(
            opacity: 1.0 - _fadeOut.value,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 电池充能环
                  SizedBox(
                    width: 140,
                    height: 140,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        CustomPaint(
                          size: const Size(140, 140),
                          painter: _ChargeRingPainter(progress: p, accent: paint.accent, glow: paint.glow),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '$soc',
                              style: TextStyle(
                                fontSize: 36,
                                fontWeight: FontWeight.w800,
                                color: paint.text,
                                height: 1.0,
                              ),
                            ),
                            Text('%',
                                style: TextStyle(fontSize: 14, color: paint.accent, fontWeight: FontWeight.bold)),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 28),
                  // 粒子星尘
                  SizedBox(
                    width: 220,
                    height: 60,
                    child: CustomPaint(
                      painter: _StardustPainter(progress: p, themePaint: paint),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'YumikoToysRR for NIO',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: paint.text,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '安卓版 · 萌动艺术风车况看板',
                    style: TextStyle(fontSize: 11, color: paint.textSoft),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ChargeRingPainter extends CustomPainter {
  final double progress;
  final Color accent;
  final Color glow;
  _ChargeRingPainter({required this.progress, required this.accent, required this.glow});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 8;
    final trackPaint = Paint()
      ..color = accent.withValues(alpha: 0.12)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8;
    canvas.drawCircle(center, radius, trackPaint);

    final arcPaint = Paint()
      ..shader = SweepGradient(
        startAngle: -math.pi / 2,
        endAngle: 2 * math.pi - math.pi / 2,
        colors: [accent, glow, accent],
        transform: const GradientRotation(-math.pi / 2),
      ).createShader(Rect.fromCircle(center: center, radius: radius))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      arcPaint,
    );

    // 完成瞬间冲击波
    if (progress > 0.96) {
      final wave = (progress - 0.96) / 0.04;
      final wavePaint = Paint()
        ..color = accent.withValues(alpha: (1 - wave) * 0.5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3;
      canvas.drawCircle(center, radius + wave * 20, wavePaint);
    }
  }

  @override
  bool shouldRepaint(_ChargeRingPainter old) =>
      old.progress != progress || old.accent != accent;
}

class _StardustPainter extends CustomPainter {
  final double progress;
  final NIOThemePaint themePaint;
  _StardustPainter({required this.progress, required this.themePaint});

  @override
  void paint(Canvas canvas, Size size) {
    final rng = math.Random(42);
    for (var i = 0; i < 26; i++) {
      final x = rng.nextDouble() * size.width;
      final phase = rng.nextDouble();
      final y = size.height * (1 - ((progress * 1.4 + phase) % 1.0));
      final alpha = ((progress * 1.4 + phase) % 1.0);
      final dotPaint = Paint()
        ..color = themePaint.glow.withValues(alpha: alpha * 0.7)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(Offset(x, y), 1.0 + rng.nextDouble() * 1.6, dotPaint);
    }
  }

  @override
  bool shouldRepaint(_StardustPainter old) => old.progress != progress;
}
