import 'package:flutter/material.dart';

import '../core/app_theme.dart';

/// Sunucudan gelen risk seviyeleri.
enum RiskLevel { unknown, low, medium, high, critical }

RiskLevel riskLevelFromApi(String? raw) {
  switch (raw) {
    case 'DUSUK':
      return RiskLevel.low;
    case 'ORTA':
      return RiskLevel.medium;
    case 'YUKSEK':
      return RiskLevel.high;
    case 'KRITIK':
      return RiskLevel.critical;
    default:
      return RiskLevel.unknown;
  }
}

extension RiskLevelView on RiskLevel {
  String get title {
    switch (this) {
      case RiskLevel.unknown:
        return 'Analiz ediliyor';
      case RiskLevel.low:
        return 'Güvenli görünüyor';
      case RiskLevel.medium:
        return 'Dikkat';
      case RiskLevel.high:
        return 'Yüksek risk';
      case RiskLevel.critical:
        return 'Çok yüksek risk';
    }
  }

  Color get color {
    switch (this) {
      case RiskLevel.unknown:
        return AppColors.info;
      case RiskLevel.low:
        return AppColors.safe;
      case RiskLevel.medium:
        return AppColors.caution;
      case RiskLevel.high:
        return AppColors.danger;
      case RiskLevel.critical:
        return AppColors.critical;
    }
  }

  IconData get icon {
    switch (this) {
      case RiskLevel.unknown:
        return Icons.hourglass_top_rounded;
      case RiskLevel.low:
        return Icons.verified_user_rounded;
      case RiskLevel.medium:
        return Icons.info_rounded;
      case RiskLevel.high:
        return Icons.warning_amber_rounded;
      case RiskLevel.critical:
        return Icons.gpp_maybe_rounded;
    }
  }
}

/// Görüşmenin o anki risk durumu.
class RiskState {
  final double score;
  final RiskLevel level;
  final String message;
  final bool shouldWarn;
  final bool shouldTerminate;
  final int analyzedChunks;
  final double speechSeconds;

  const RiskState({
    this.score = 0,
    this.level = RiskLevel.unknown,
    this.message = 'Ses analiz ediliyor...',
    this.shouldWarn = false,
    this.shouldTerminate = false,
    this.analyzedChunks = 0,
    this.speechSeconds = 0,
  });

  factory RiskState.fromJson(Map<String, dynamic> json) => RiskState(
        score: (json['score'] as num?)?.toDouble() ?? 0,
        level: riskLevelFromApi(json['level'] as String?),
        message: json['message'] as String? ?? '',
        shouldWarn: json['should_warn'] as bool? ?? false,
        shouldTerminate: json['should_terminate'] as bool? ?? false,
        analyzedChunks: (json['analyzed_chunks'] as num?)?.toInt() ?? 0,
        speechSeconds: (json['speech_seconds'] as num?)?.toDouble() ?? 0,
      );
}

/// Tek bir 4 saniyelik parçanın sonucu.
class ChunkResult {
  final int index;
  final double probReal;
  final double probFake;
  final String label;
  final double attentionWav2vec;
  final double attentionLfcc;

  const ChunkResult({
    required this.index,
    required this.probReal,
    required this.probFake,
    required this.label,
    this.attentionWav2vec = 0,
    this.attentionLfcc = 0,
  });

  bool get isFake => label == 'FAKE';

  factory ChunkResult.fromJson(Map<String, dynamic> json) => ChunkResult(
        index: (json['index'] as num?)?.toInt() ?? 0,
        probReal: (json['prob_real'] as num?)?.toDouble() ?? 0,
        probFake: (json['prob_fake'] as num?)?.toDouble() ?? 0,
        label: json['label'] as String? ?? 'REAL',
        attentionWav2vec: (json['attention_wav2vec'] as num?)?.toDouble() ?? 0,
        attentionLfcc: (json['attention_lfcc'] as num?)?.toDouble() ?? 0,
      );
}

/// Dosya analizi sonucu.
class FileAnalysis {
  final String filename;
  final double durationS;
  final String verdict;
  final double probFake;
  final double probReal;
  final double riskScore;
  final List<ChunkResult> chunks;

  const FileAnalysis({
    required this.filename,
    required this.durationS,
    required this.verdict,
    required this.probFake,
    required this.probReal,
    required this.riskScore,
    required this.chunks,
  });

  bool get isFake => verdict == 'FAKE';

  factory FileAnalysis.fromJson(Map<String, dynamic> json) {
    final v = (json['verdict'] as Map).cast<String, dynamic>();
    return FileAnalysis(
      filename: json['filename'] as String? ?? 'ses',
      durationS: (json['duration_s'] as num?)?.toDouble() ?? 0,
      verdict: v['label'] as String? ?? 'UNKNOWN',
      probFake: (v['prob_fake'] as num?)?.toDouble() ?? 0,
      probReal: (v['prob_real'] as num?)?.toDouble() ?? 0,
      riskScore: (json['risk_score'] as num?)?.toDouble() ?? 0,
      chunks: ((json['chunks'] as List?) ?? const [])
          .map((e) => ChunkResult.fromJson((e as Map).cast<String, dynamic>()))
          .toList(),
    );
  }
}

/// Konuşma dökümüne ait dolandırıcılık içerik skoru.
class FraudTextAnalysis {
  final String verdict;
  final double riskScore;
  final double probabilityFraud;
  final double threshold;
  final String model;
  final String text;
  final String meaning;

  const FraudTextAnalysis({
    required this.verdict,
    required this.riskScore,
    required this.probabilityFraud,
    required this.threshold,
    required this.model,
    required this.text,
    required this.meaning,
  });

  bool get isFraudRisk => verdict == 'FRAUD_RISK';

  factory FraudTextAnalysis.fromJson(Map<String, dynamic> json) =>
      FraudTextAnalysis(
        verdict: json['verdict'] as String? ?? 'UNKNOWN',
        riskScore: (json['risk_score'] as num?)?.toDouble() ?? 0,
        probabilityFraud:
            (json['probability_fraud'] as num?)?.toDouble() ?? 0,
        threshold: (json['threshold'] as num?)?.toDouble() ?? 0.5,
        model: json['model'] as String? ?? 'unknown',
        text: json['text'] as String? ?? '',
        meaning: json['meaning'] as String? ??
            'Metin içeriği risk puanı; kişinin kimliğine dair hüküm değildir.',
      );
}

/// İki ayrı modelin aynı ses kaydı/döküm için ürettiği sonuçlar.
class MultimodalAnalysis {
  final FileAnalysis deepfake;
  final FraudTextAnalysis fraudContent;
  final String transcript;
  final String transcriptSource;
  final String meaning;

  const MultimodalAnalysis({
    required this.deepfake,
    required this.fraudContent,
    required this.transcript,
    required this.transcriptSource,
    required this.meaning,
  });

  factory MultimodalAnalysis.fromJson(
    Map<String, dynamic> json, {
    required String filename,
  }) {
    final deepfake = (json['deepfake'] as Map).cast<String, dynamic>();
    final fraud = (json['fraud_content'] as Map).cast<String, dynamic>();
    final audio = FileAnalysis.fromJson({
      'filename': filename,
      'duration_s': json['duration_s'],
      'verdict': deepfake['verdict'],
      'risk_score': deepfake['risk_score'],
      'chunks': deepfake['chunks'],
    });
    return MultimodalAnalysis(
      deepfake: audio,
      fraudContent: FraudTextAnalysis.fromJson(fraud),
      transcript: json['transcript'] as String? ?? '',
      transcriptSource: json['transcript_source'] as String? ?? 'unknown',
      meaning: json['meaning'] as String? ??
          'Ses ve metin riskleri ayrı değerlendirilir.',
    );
  }
}

/// Geçmiş listesinde saklanan görüşme kaydı (ses verisi saklanmaz).
class CallRecord {
  final DateTime time;
  final String source;
  final double riskScore;
  final RiskLevel level;
  final int analyzedChunks;
  final String verdict;

  const CallRecord({
    required this.time,
    required this.source,
    required this.riskScore,
    required this.level,
    required this.analyzedChunks,
    required this.verdict,
  });

  Map<String, dynamic> toJson() => {
        'time': time.toIso8601String(),
        'source': source,
        'risk': riskScore,
        'level': level.name,
        'chunks': analyzedChunks,
        'verdict': verdict,
      };

  factory CallRecord.fromJson(Map<String, dynamic> json) => CallRecord(
        time: DateTime.tryParse(json['time'] as String? ?? '') ?? DateTime.now(),
        source: json['source'] as String? ?? '',
        riskScore: (json['risk'] as num?)?.toDouble() ?? 0,
        level: RiskLevel.values.firstWhere(
          (e) => e.name == (json['level'] as String? ?? 'unknown'),
          orElse: () => RiskLevel.unknown,
        ),
        analyzedChunks: (json['chunks'] as num?)?.toInt() ?? 0,
        verdict: json['verdict'] as String? ?? 'UNKNOWN',
      );
}
