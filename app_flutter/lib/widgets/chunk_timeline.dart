import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../models/risk_models.dart';

/// Son analiz edilen 4 saniyelik parçaların şeridi.
/// Her çubuk bir parçanın yapay ses olasılığını gösterir.
class ChunkTimeline extends StatelessWidget {
  const ChunkTimeline({super.key, required this.chunks, this.maxBars = 24});

  final List<ChunkResult> chunks;
  final int maxBars;

  Color _barColor(double pFake) {
    if (pFake >= 0.8) return AppColors.critical;
    if (pFake >= 0.6) return AppColors.danger;
    if (pFake >= 0.35) return AppColors.caution;
    return AppColors.safe;
  }

  @override
  Widget build(BuildContext context) {
    final shown = chunks.length <= maxBars
        ? chunks
        : chunks.sublist(chunks.length - maxBars);

    if (shown.isEmpty) {
      return const SizedBox(
        height: 72,
        child: Center(
          child: Text('Henüz analiz edilen ses parçası yok',
              style: TextStyle(color: AppColors.muted)),
        ),
      );
    }

    return SizedBox(
      height: 72,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final c in shown)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Tooltip(
                  message:
                      'Parça ${c.index + 1} — yapay: %${(c.probFake * 100).toStringAsFixed(0)}',
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 350),
                    height: 12 + 56 * c.probFake.clamp(0.0, 1.0),
                    decoration: BoxDecoration(
                      color: _barColor(c.probFake),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
