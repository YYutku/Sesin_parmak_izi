import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:permission_handler/permission_handler.dart' as permissions;
import 'package:web_socket_channel/web_socket_channel.dart';

import '../core/app_config.dart';
import '../models/risk_models.dart';
import 'audio_capture.dart';
import 'call_audio_accessibility.dart';

enum MonitorStatus { idle, connecting, listening, stopping, error }

/// Canlı görüşme izlemesinin tamamını yöneten sınıf:
/// mikrofon akışı -> WebSocket -> risk güncellemesi -> uyarı.
class CallMonitor extends ChangeNotifier {
  CallMonitor(this.config) {
    if (_androidBackground) {
      _protection.setMethodCallHandler((call) async {
        if (call.method == 'stopRequested') {
          await stop();
        }
      });
    }
  }

  static const MethodChannel _protection =
      MethodChannel('sesin_parmak_izi/protection');
  bool get _androidBackground =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  int _runId = 0;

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
  String? _lastNotification;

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
    final run = ++_runId;
    _reset();
    status = MonitorStatus.connecting;
    notifyListeners();

    try {
      if (_androidBackground &&
          !await _callAudioAccessibility.isEnabled()) {
        throw StateError(
          'Önce Ayarlar > Telefon görüşmesinde ses erişimi bölümünden '
          'sesin_parmak_izi çağrı sesi erişimini açın.',
        );
      }
      if (!await _capture.hasPermission()) {
        throw StateError('Mikrofon izni gerekiyor.');
      }
      if (run != _runId) return;
      if (_androidBackground) {
        await permissions.Permission.notification.request();
        if (run != _runId) return;
        // Android requires starting the microphone service while the app is visible.
        await _protection.invokeMethod<void>('startProtection');
        if (run != _runId) {
          await _finishProtection();
          return;
        }
      }

      final channel = WebSocketChannel.connect(config.wsUri('/v1/stream'));
      _channel = channel;
      await channel.ready.timeout(const Duration(seconds: 12));
      if (run != _runId) return;
      _wsSub = channel.stream.listen(
        _onServerMessage,
        onError: (Object e) => _fail('Bağlantı hatası: $e'),
        onDone: () {
          if (status == MonitorStatus.listening || status == MonitorStatus.connecting) {
            _fail('Sunucu bağlantısı kapandı.');
          }
        },
      );

      await _capture.start(
        (Uint8List bytes) {
          final ch = _channel;
          if (ch != null && status != MonitorStatus.idle &&
              status != MonitorStatus.stopping) {
            ch.sink.add(bytes);
          }
        },
        onError: (Object e) => _fail('Mikrofon hatası: $e'),
      );
      if (run != _runId) {
        await _capture.stop();
        return;
      }
      _startedAt = DateTime.now();
      status = MonitorStatus.listening;
      await _speak('Koruma başladı. Görüşmeyi hoparlöre alın, ses ve konuşma içeriğini analiz ediyorum.');
      notifyListeners();
    } catch (e) {
      if (run != _runId) return;
      await _fail('Başlatılamadı: $e');
    }
  }

  void _updateBackgroundNotification(String message) {
    if (!_androidBackground || _lastNotification == message) return;
    _lastNotification = message;
    _protection.invokeMethod<void>('updateProtection', message).catchError((_) {});
  }

  Future<void> _finishProtection() async {
    if (!_androidBackground) return;
    try {
      await _protection.invokeMethod<void>('finishProtection');
    } catch (_) {}
  }
  // --------------------------------------------------------------------
  Future<void> stop() async {
    if (status == MonitorStatus.idle || status == MonitorStatus.stopping) return;
    final wasListening = status == MonitorStatus.listening;
    ++_runId;
    status = MonitorStatus.stopping;
    notifyListeners();
    // Release the microphone immediately, including when stopped from the notification.
    try { await _capture.stop(); } catch (_) {}
    if (wasListening) {
      try {
        _summaryWaiter = Completer<void>();
        _channel?.sink.add('end');
        await _summaryWaiter!.future.timeout(const Duration(seconds: 20));
      } catch (_) {}
    }
    _summaryWaiter = null;
    await _teardown();
    await _finishProtection();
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
        _updateBackgroundNotification('Ses analizi: ${risk.level.title}');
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
    if (fraudContent?['verdict'] == 'FRAUD_RISK') {
      _updateBackgroundNotification('Konuşma içeriğinde dolandırıcılık riski var.');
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
    try { await _capture.stop(); } catch (_) {}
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
    _lastNotification = null;
    chunks.clear();
    sessionId = null;
    lastSummary = null;
    _lastAnnouncedLevel = RiskLevel.unknown;
  }

  Future<void> _fail(String message) async {
    if (status == MonitorStatus.stopping || status == MonitorStatus.error) return;
    ++_runId;
    status = MonitorStatus.stopping;
    await _teardown();
    await _finishProtection();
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
