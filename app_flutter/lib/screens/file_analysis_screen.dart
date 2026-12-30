import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_theme.dart';
import '../models/risk_models.dart';
import '../services/api_client.dart';
import '../services/history_store.dart';
import '../widgets/chunk_timeline.dart';

/// Ses ve isteğe bağlı konuşma dökümünü ayrı modellerle analiz eder.
class FileAnalysisScreen extends StatefulWidget {
  const FileAnalysisScreen({super.key});

  @override
  State<FileAnalysisScreen> createState() => _FileAnalysisScreenState();
}

class _FileAnalysisScreenState extends State<FileAnalysisScreen> {
  final HistoryStore _history = HistoryStore();
  final TextEditingController _transcriptCtrl = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _audioPath;
  String? _audioName;
  FileAnalysis? _audioResult;
  FraudTextAnalysis? _textResult;
  MultimodalAnalysis? _multiResult;

  RiskLevel _levelFor(double score) {
    if (score >= 80) return RiskLevel.critical;
    if (score >= 60) return RiskLevel.high;
    if (score >= 35) return RiskLevel.medium;
    return RiskLevel.low;
  }

  Future<void> _pickAudio() async {
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['wav', 'mp3', 'm4a', 'ogg', 'flac'],
      );
      final file = picked?.files.single;
      if (file?.path == null) return;
      setState(() {
        _audioPath = file!.path;
        _audioName = file.name;
        _audioResult = null;
        _textResult = null;
        _multiResult = null;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = 'Ses dosyası seçilemedi: $e');
    }
  }

  Future<void> _analyzeAudioOnly() async {
    final path = _audioPath;
    if (path == null) {
      setState(() => _error = 'Önce bir ses dosyası seçin.');
      return;
    }
    await _run(() async {
      final result = await context.read<ApiClient>().analyzeFile(
            path,
            filename: _audioName,
          );
      await _saveAudioHistory(result);
      if (mounted) setState(() => _audioResult = result);
    });
  }

  Future<void> _analyzeBoth() async {
    final path = _audioPath;
    final transcript = _transcriptCtrl.text.trim();
    if (path == null) {
      setState(() => _error = 'İki modeli kullanmak için önce ses dosyası seçin.');
      return;
    }
    await _run(() async {
      final result = await context.read<ApiClient>().analyzeMultimodal(
            path,
            transcript: transcript.isEmpty ? null : transcript,
            filename: _audioName,
          );
      await _saveAudioHistory(result.deepfake);
      if (mounted) setState(() => _multiResult = result);
    });
  }

  Future<void> _analyzeTextOnly() async {
    final transcript = _transcriptCtrl.text.trim();
    if (transcript.isEmpty) {
      setState(() => _error = 'Önce konuşma dökümünü girin.');
      return;
    }
    await _run(() async {
      final result =
          await context.read<ApiClient>().analyzeTranscript(transcript);
      if (mounted) setState(() => _textResult = result);
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
      _audioResult = null;
      _textResult = null;
      _multiResult = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveAudioHistory(FileAnalysis result) async {
    await _history.add(CallRecord(
      time: DateTime.now(),
      source: result.filename,
      riskScore: result.riskScore,
      level: _levelFor(result.riskScore),
      analyzedChunks: result.chunks.length,
      verdict: result.verdict,
    ));
  }

  @override
  void dispose() {
    _transcriptCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ses ve metin analizi')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Ses modeli kaydın yapay olup olmadığını, metin modeli ise '
                'konuşmadaki dolandırıcılık örüntülerini değerlendirir.',
              ),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: _busy ? null : _pickAudio,
                icon: const Icon(Icons.folder_open_rounded, size: 26),
                label: Text(_audioName ?? 'Ses dosyası seç'),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _transcriptCtrl,
                minLines: 4,
                maxLines: 10,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Konuşma dökümü (isteğe bağlı)',
                  hintText:
                      'Boş bırakırsanız sunucu Türkçe konuşmayı otomatik yazıya çevirir',
                  alignLabelWithHint: true,
                ),
                onChanged: (_) {
                  if (_textResult != null || _multiResult != null) {
                    setState(() {
                      _textResult = null;
                      _multiResult = null;
                    });
                  }
                },
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _busy ? null : _analyzeBoth,
                icon: const Icon(Icons.shield_rounded),
                label: const Text('Ses + otomatik döküm + analiz'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _busy ? null : _analyzeTextOnly,
                icon: const Icon(Icons.text_snippet_outlined),
                label: const Text('Yalnızca metni analiz et'),
              ),
              if (_audioPath != null) ...[
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: _busy ? null : _analyzeAudioOnly,
                  icon: const Icon(Icons.graphic_eq_rounded),
                  label: const Text('Yalnızca sesi analiz et'),
                ),
              ],
              if (_busy) ...[
                const SizedBox(height: 16),
                const LinearProgressIndicator(),
                const SizedBox(height: 8),
                const Text('Sunucu modelleri çalıştırıyor...'),
              ],
              if (_error != null) ...[
                const SizedBox(height: 16),
                _MessageCard(
                  message: _error!,
                  color: AppColors.danger,
                  icon: Icons.error_outline_rounded,
                ),
              ],
              if (_multiResult case final result?) ...[
                const SizedBox(height: 18),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          result.transcriptSource == 'whisper'
                              ? 'Otomatik Türkçe döküm'
                              : 'Kullanılan konuşma dökümü',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 6),
                        Text(result.transcript),
                      ],
                    ),
                  ),
                ),
                _ScoreCard(
                  title: 'Ses yapaylığı riski',
                  subtitle: result.deepfake.isFake
                      ? 'Yapay ses olasılığı yüksek.'
                      : 'Yapay ses sinyali düşük.',
                  score: result.deepfake.riskScore,
                  color: result.deepfake.isFake
                      ? AppColors.danger
                      : AppColors.safe,
                  detail:
                      'Wav2Vec + LFCC ses modeli · ${result.deepfake.chunks.length} parça',
                ),
                _ScoreCard(
                  title: 'Dolandırıcılık içerik riski',
                  subtitle: result.fraudContent.isFraudRisk
                      ? 'Metinde dolandırıcılık örüntüsü bulundu.'
                      : 'Metinde belirgin örüntü bulunmadı.',
                  score: result.fraudContent.riskScore,
                  color: result.fraudContent.isFraudRisk
                      ? AppColors.danger
                      : AppColors.safe,
                  detail:
                      'Türkçe metin modeli · eşik %${(result.fraudContent.threshold * 100).toStringAsFixed(0)}',
                ),
                _MessageCard(
                  message: result.meaning,
                  color: AppColors.info,
                  icon: Icons.info_outline_rounded,
                ),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Ses parçalarının yapaylık skoru',
                            style: TextStyle(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 8),
                        ChunkTimeline(chunks: result.deepfake.chunks, maxBars: 30),
                      ],
                    ),
                  ),
                ),
              ],
              if (_textResult case final result?) ...[
                const SizedBox(height: 18),
                _ScoreCard(
                  title: 'Dolandırıcılık içerik riski',
                  subtitle: result.isFraudRisk
                      ? 'Metinde dolandırıcılık örüntüsü bulundu.'
                      : 'Metinde belirgin örüntü bulunmadı.',
                  score: result.riskScore,
                  color: result.isFraudRisk ? AppColors.danger : AppColors.safe,
                  detail:
                      'Eşik %${(result.threshold * 100).toStringAsFixed(0)} · ${result.model}',
                ),
                _MessageCard(
                  message: result.meaning,
                  color: AppColors.info,
                  icon: Icons.info_outline_rounded,
                ),
              ],
              if (_audioResult case final result?) ...[
                const SizedBox(height: 18),
                _ScoreCard(
                  title: 'Ses yapaylığı riski',
                  subtitle: result.isFake
                      ? 'Yapay ses olasılığı yüksek.'
                      : 'Yapay ses sinyali düşük.',
                  score: result.riskScore,
                  color: result.isFake ? AppColors.danger : AppColors.safe,
                  detail:
                      'Wav2Vec + LFCC ses modeli · ${result.chunks.length} parça',
                ),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: ChunkTimeline(chunks: result.chunks, maxBars: 30),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              const Text(
                'İki risk puanı ayrı sonuçlardır. Metin puanı arayanın kimliğini '
                'belirlemez; konuşma dökümünün doğruluğu sonucu etkiler.',
                style: TextStyle(fontSize: 13),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScoreCard extends StatelessWidget {
  const _ScoreCard({
    required this.title,
    required this.subtitle,
    required this.score,
    required this.color,
    required this.detail,
  });

  final String title;
  final String subtitle;
  final double score;
  final Color color;
  final String detail;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Text(subtitle,
                  style: TextStyle(color: color, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: (score / 100).clamp(0, 1),
                minHeight: 10,
                color: color,
                backgroundColor: color.withOpacity(0.15),
              ),
              const SizedBox(height: 6),
              Text('Risk puanı: %${score.toStringAsFixed(1)}'),
              Text(detail, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      );
}

class _MessageCard extends StatelessWidget {
  const _MessageCard({
    required this.message,
    required this.color,
    required this.icon,
  });

  final String message;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Card(
        color: Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color),
              const SizedBox(width: 10),
              Expanded(child: Text(message)),
            ],
          ),
        ),
      );
}
