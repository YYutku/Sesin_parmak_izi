import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../core/app_config.dart';
import '../models/risk_models.dart';
import 'audio_capture.dart';
import 'call_audio_accessibility.dart';

enum MonitorStatus { idle, connecting, listening, stopping, error }

/// Canlı görüşme izlemesinin tamamını yöneten sınıf:
/// mikrofon akışı -> WebSocket -> risk güncellemesi -> uyarı.
class CallMonitor extends ChangeNotifier {
  CallMonitor(this.config);

  final AppConfig config;
  final AudioCapture _capture = AudioCapture();
  final CallAudioAccessibility _callAudioAccessibility =
      CallAudioAccessibility();
  final FlutterTts _tts = FlutterTts();

  WebSocketChannel? _channel;
  StreamSubscription? _wsSub;
  Completer<void>? _summaryWaiter;
  DateTime? _startedAt;
  RiskLevel _lastAnnouncedLevel = RiskLevel.unknown;
  bool _fraudWarned = false;

  MonitorStatus status = MonitorStatus.idle;
  String? errorMessage;
  RiskState risk = const RiskState();
  Map<String, dynamic>? fraudContent;
  String? latestTranscript;
  double? lastTranscriptWindowSeconds;
  String? asrErrorMessage;
  final List<ChunkResult> chunks = <ChunkResult>[];
  String? sessionId;
  Map<String, dynamic>? lastSummary;

  bool get isActive =>
      status == MonitorStatus.listening ||
      status == MonitorStatus.connecting ||
      status == MonitorStatus.stopping;

  Duration get elapsed =>
      _startedAt == null ? Duration.zero : DateTime.now().difference(_startedAt!);

  // --------------------------------------------------------------------
  Future<void> start() async {
    if (isActive) return;
    _reset();
    status = MonitorStatus.connecting;
    notifyListeners();

    try {
      if (defaultTargetPlatform == TargetPlatform.android &&
          !await _callAudioAccessibility.isEnabled()) {
        throw StateError(
          'Önce Ayarlar > Telefon görüşmesinde ses erişimi bölümünden '
          'sesin_parmak_izi çağrı sesi erişimini açın.',
        );
      }
      if (!await _capture.hasPermission()) {
        throw StateError('Mikrofon izni gerekiyor.');
      }

      final uri = config.wsUri('/v1/stream');
      final channel = WebSocketChannel.connect(uri);
      await channel.ready.timeout(const Duration(seconds: 12));
      _channel = channel;

      _wsSub = channel.stream.listen(
        _onServerMessage,
        onError: (Object e) => _fail('Bağlantı hatası: $e'),
        onDone: () {
          if (status == MonitorStatus.listening) {
            _fail('Sunucu bağlantısı kapandı.');
          }
        },
      );

      await _capture.start(
        (Uint8List bytes) {
          final ch = _channel;
          if (ch != null && status != MonitorStatus.idle) {
            ch.sink.add(bytes);
          }
        },
        onError: (Object e) => _fail('Mikrofon hatası: $e'),
      );

      _startedAt = DateTime.now();
      status = MonitorStatus.listening;
      await _speak(
          'Koruma başladı. Görüşmeyi hoparlöre alın, ses ve konuşma içeriğini analiz ediyorum.');
    } catch (e) {
      await _teardown();
      _fail('Başlatılamadı: $e');
      return;
    }
    notifyListeners();
  }

  // --------------------------------------------------------------------
  Future<void> stop() async {
    if (status == MonitorStatus.idle) return;
    status = MonitorStatus.stopping;
    notifyListeners();

    try {
      _summaryWaiter = Completer<void>();
      _channel?.sink.add('end');
      // Sunucu kalan ses penceresini de çözüp son sonucu gönderir.
      await _summaryWaiter!.future.timeout(const Duration(minutes: 5));
    } on TimeoutException {
      // Kapanışta son özet gelmese de istemciyi sonsuza kadar bekletme.
    } catch (_) {}
    _summaryWaiter = null;

    await _teardown();

    status = MonitorStatus.idle;
    notifyListeners();
  }

  // --------------------------------------------------------------------
  void _onServerMessage(dynamic raw) {
    if (raw is! String) return;
    late final Map<String, dynamic> msg;
    try {
      msg = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return;
    }

    switch (msg['type']) {
      case 'ready':
        sessionId = msg['session_id'] as String?;
        break;
      case 'risk':
        risk = RiskState.fromJson((msg['risk'] as Map).cast<String, dynamic>());
        final incoming = ((msg['chunks'] as List?) ?? const [])
            .map((e) => ChunkResult.fromJson((e as Map).cast<String, dynamic>()));
        chunks.addAll(incoming);
        if (chunks.length > 60) chunks.removeRange(0, chunks.length - 60);
        _applyFraudUpdate(msg);
        _reactToRisk();
        break;
      case 'fraud_update':
        lastTranscriptWindowSeconds =
            (msg['window_duration_s'] as num?)?.toDouble();
        asrErrorMessage = null;
        _applyFraudUpdate(msg, replaceEmptyTranscript: true);
        break;
      case 'summary':
        lastSummary = msg;
        lastTranscriptWindowSeconds = null;
        _applyFraudUpdate(msg);
        final waiter = _summaryWaiter;
        if (waiter != null && !waiter.isCompleted) waiter.complete();
        break;
      case 'asr_error':
        asrErrorMessage = msg['detail'] as String? ??
            'Konuşma metne çevrilemedi; ses modeli çalışmaya devam ediyor.';
        break;
      case 'error':
        _fail(msg['detail'] as String? ?? 'Sunucu hatası');
        return;
    }
    notifyListeners();
  }

  void _applyFraudUpdate(
    Map<String, dynamic> msg, {
    bool replaceEmptyTranscript = false,
  }) {
    final raw = msg['fraud_content'];
    if (raw is Map) fraudContent = raw.cast<String, dynamic>();
    final text = msg['transcript'] as String?;
    if (text != null && (text.trim().isNotEmpty || replaceEmptyTranscript)) {
      latestTranscript = text.trim();
    }
    if (!_fraudWarned && fraudContent?['verdict'] == 'FRAUD_RISK') {
      _fraudWarned = true;
      HapticFeedback.mediumImpact();
      _speak('Dikkat. Konuşma içeriğinde dolandırıcılık riski saptandı. '
          'Şifre, doğrulama kodu veya para paylaşmayın.');
    }
  }

  /// Seviye yükseldiğinde titreşim + sesli uyarı. Aynı seviye tekrarlanmaz.
  void _reactToRisk() {
    if (!risk.shouldWarn) return;
    if (risk.level.index <= _lastAnnouncedLevel.index) return;
    _lastAnnouncedLevel = risk.level;

    if (risk.level == RiskLevel.critical) {
      HapticFeedback.heavyImpact();
    } else {
      HapticFeedback.mediumImpact();
    }
    _speak(risk.message);
  }

  Future<void> _speak(String text) async {
    if (!config.voiceAlerts || text.isEmpty) return;
    try {
      await _tts.setLanguage('tr-TR');
      await _tts.setSpeechRate(0.45);
      await _tts.speak(text);
    } catch (_) {
      // TTS yoksa sessizce geç; görsel uyarı yeterli.
    }
  }

  Future<void> _teardown() async {
    await _capture.stop();
    await _wsSub?.cancel();
    _wsSub = null;
    try {
      await _channel?.sink.close();
    } catch (_) {}
    _channel = null;
  }

  void _reset() {
    errorMessage = null;
    risk = const RiskState();
    fraudContent = null;
    latestTranscript = null;
    lastTranscriptWindowSeconds = null;
    asrErrorMessage = null;
    _fraudWarned = false;
    chunks.clear();
    sessionId = null;
    lastSummary = null;
    _lastAnnouncedLevel = RiskLevel.unknown;
  }

  void _fail(String message) {
    errorMessage = message;
    status = MonitorStatus.error;
    notifyListeners();
  }

  @override
  void dispose() {
    _teardown();
    _capture.dispose();
    super.dispose();
  }
}
