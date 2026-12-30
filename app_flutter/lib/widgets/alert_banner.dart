import 'package:flutter/material.dart';

import '../models/risk_models.dart';

/// Eşik aşıldığında ekranın üstünde beliren, okunması kolay uyarı kutusu.
class AlertBanner extends StatelessWidget {
  const AlertBanner({
    super.key,
    required this.level,
    required this.message,
    this.onEndCall,
  });

  final RiskLevel level;
  final String message;
  final VoidCallback? onEndCall;

  @override
  Widget build(BuildContext context) {
    final color = level.color;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(level.icon, color: color, size: 32),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  level.title.toUpperCase(),
                  style: TextStyle(
                      color: color, fontSize: 20, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(message, style: const TextStyle(fontSize: 18, height: 1.35)),
          if (level == RiskLevel.critical && onEndCall != null) ...[
            const SizedBox(height: 14),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: color),
              onPressed: onEndCall,
              icon: const Icon(Icons.call_end_rounded, size: 28),
              label: const Text('Görüşmeyi sonlandır'),
            ),
          ],
        ],
      ),
    );
  }
}
