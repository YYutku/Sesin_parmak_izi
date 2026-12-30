import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../models/risk_models.dart';

/// Risk skorunu gösteren yarım daire gösterge.
/// Renk ve yazı birlikte değişir; renk körlüğü olan kullanıcılar için
/// seviye adı her zaman yazıyla da belirtilir.
class RiskGauge extends StatelessWidget {
  const RiskGauge({
    super.key,
    required this.score,
    required this.level,
    this.size = 240,
    this.caption,
  });

  final double score;
  final RiskLevel level;
  final double size;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final color = level.color;
    return SizedBox(
      width: size,
      height: size * 0.78,
      child: Stack(
        alignment: Alignment.center,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: (score / 100).clamp(0.0, 1.0)),
            duration: const Duration(milliseconds: 600),
            curve: Curves.easeOutCubic,
            builder: (context, value, _) => CustomPaint(
              size: Size(size, size * 0.78),
              painter: _GaugePainter(value: value, color: color),
            ),
          ),
          Padding(
            padding: EdgeInsets.only(top: size * 0.12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(level.icon, color: color, size: size * 0.16),
                const SizedBox(height: 4),
                Text(
                  score.toStringAsFixed(0),
                  style: TextStyle(
                    fontSize: size * 0.24,
                    fontWeight: FontWeight.bold,
                    color: color,
                    height: 1.0,
                  ),
                ),
                Text(
                  level.title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: size * 0.08,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
                if (caption != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      caption!,
                      style: TextStyle(
                          fontSize: size * 0.055, color: AppColors.muted),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter({required this.value, required this.color});

  final double value;
  final Color color;

  static const double _startAngle = math.pi * 0.75;
  static const double _sweepAngle = math.pi * 1.5;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.085;
    final rect = Rect.fromLTWH(
      stroke / 2,
      stroke / 2,
      size.width - stroke,
      size.width - stroke,
    );

    final bg = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = AppColors.track;
    canvas.drawArc(rect, _startAngle, _sweepAngle, false, bg);

    final fg = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(rect, _startAngle, _sweepAngle * value, false, fg);
  }

  @override
  bool shouldRepaint(covariant _GaugePainter old) =>
      old.value != value || old.color != color;
}
