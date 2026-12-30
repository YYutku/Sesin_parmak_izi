import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_theme.dart';
import '../models/risk_models.dart';
import '../services/call_monitor.dart';
import '../widgets/alert_banner.dart';
import '../widgets/chunk_timeline.dart';

class LiveCallScreen extends StatefulWidget {
  const LiveCallScreen({super.key});

  @override
  State<LiveCallScreen> createState() => _LiveCallScreenState();
}

class _LiveCallScreenState extends State<LiveCallScreen> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _showEndCallHelp() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Görüşmeyi sonlandırın'),
        content: const Text(
          'Telefon uygulamasına geçip kırmızı kapatma tuşuna basın. '
          'Arayan kişiye hiçbir kişisel bilgi, şifre veya para transferi '
          'bilgisi vermeyin.',
          style: TextStyle(fontSize: 17, height: 1.4),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Anladım'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final monitor = context.watch<CallMonitor>();
    final risk = monitor.risk;
    final active = monitor.isActive;
    final fraud = monitor.fraudContent;
    final fraudScore = (fraud?['risk_score'] as num?)?.toDouble();
    final fraudFlag = fraud?['verdict'] == 'FRAUD_RISK';

    return Scaffold(
      appBar: AppBar(title: const Text('Görüşme koruması')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (monitor.status == MonitorStatus.error &&
                  monitor.errorMessage != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline_rounded,
                          color: AppColors.danger),
                      const SizedBox(width: 10),
                      Expanded(child: Text(monitor.errorMessage!)),
                    ],
                  ),
                ),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Yapay ses / deepfake riski',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              !active || risk.analyzedChunks == 0
                                  ? 'Ses modeli analiz sonucu bekleniyor'
                                  : risk.level.title,
                            ),
                          ),
                          Text('%${risk.score.toStringAsFixed(1)}'),
                        ],
                      ),
                      const SizedBox(height: 8),
                      LinearProgressIndicator(
                        value: !active || risk.analyzedChunks == 0
                            ? 0
                            : (risk.score / 100).clamp(0.0, 1.0),
                        minHeight: 9,
                        color: AppColors.danger,
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: Divider(),
                      ),
                      const Text(
                        'Dolandırıcılık içerik riski',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      if (monitor.asrErrorMessage != null)
                        Text(
                          'Metin analizi kullanılamıyor: ${monitor.asrErrorMessage}',
                          style: const TextStyle(color: AppColors.danger),
                        )
                      else if (fraudScore == null)
                        Text(active
                            ? 'İlk konuşma metni ve dolandırıcılık oranı 10 saniye içinde gelir.'
                            : 'Koruma başladığında metin ve dolandırıcılık oranı her 10 saniyede güncellenir.')
                      else
                        Text(
                          fraudFlag
                              ? 'Konuşmada dolandırıcılık örüntüsü şüphesi var.'
                              : 'Şu ana kadarki metinde belirgin dolandırıcılık sinyali yok.',
                          style: TextStyle(
                            color: fraudFlag ? AppColors.danger : AppColors.safe,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      const SizedBox(height: 8),
                      LinearProgressIndicator(
                        value: fraudScore == null
                            ? 0
                            : (fraudScore / 100).clamp(0.0, 1.0),
                        minHeight: 9,
                        color: fraudFlag ? AppColors.danger : AppColors.safe,
                      ),
                      if (fraudScore != null) ...[
                        const SizedBox(height: 5),
                        Text('Dolandırıcılık olasılığı: %${fraudScore.toStringAsFixed(1)}'),
                      ],
                      if (monitor.latestTranscript != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          '${monitor.lastTranscriptWindowSeconds == null ? 'Konuşma dökümü' : 'Son ${monitor.lastTranscriptWindowSeconds!.toStringAsFixed(0)} saniyenin dökümü'}: '
                          '${monitor.latestTranscript!.isEmpty ? 'Konuşma metni çıkarılamadı.' : monitor.latestTranscript}',
                          style: const TextStyle(fontSize: 13),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              if (risk.shouldWarn)
                AlertBanner(
                  level: risk.level,
                  message: risk.message,
                  onEndCall: _showEndCallHelp,
                )
              else
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Text(
                      active
                          ? risk.message
                          : 'Koruma başlatıldığında karşı taraftan gelen ses '
                              'dört saniyelik parçalarda incelenir; konuşma '
                              'metni ve dolandırıcılık oranı her 10 saniyede '
                              'güncellenir.',
                      style: const TextStyle(fontSize: 17, height: 1.4),
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Son ses parçaları',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 6),
                      ChunkTimeline(chunks: monitor.chunks),
                      const SizedBox(height: 6),
                      const Text(
                        'Yeşil: doğal insan sesi · Kırmızı: yapay ses izleri. '
                        'İçerik riski ayrı hesaplanır.',
                        style: TextStyle(fontSize: 13, color: AppColors.muted),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),
              if (!active)
                FilledButton.icon(
                  onPressed: () => context.read<CallMonitor>().start(),
                  icon: const Icon(Icons.play_arrow_rounded, size: 30),
                  label: const Text('Korumayı başlat'),
                )
              else
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: AppColors.border),
                  onPressed: monitor.status == MonitorStatus.stopping
                      ? null
                      : () => context.read<CallMonitor>().stop(),
                  icon: Icon(
                    monitor.status == MonitorStatus.stopping
                        ? Icons.hourglass_top_rounded
                        : Icons.stop_rounded,
                    size: 30,
                  ),
                  label: Text(monitor.status == MonitorStatus.stopping
                      ? 'Son parçalar analiz ediliyor...'
                      : 'Korumayı durdur'),
                ),
              const SizedBox(height: 14),
              const Text(
                'Görüşmeyi hoparlöre aldığınızda ses, deepfake analizi ve '
                'Türkçe konuşma çözümü için işlenir. Ses, görüşme boyunca '
                'sunucuda geçici bellekte tutulur; dosya olarak kaydedilmez.',
                textAlign: TextAlign.center,
                style:
                    TextStyle(fontSize: 13, color: AppColors.muted, height: 1.4),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
