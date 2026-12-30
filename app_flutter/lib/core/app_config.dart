import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Sunucu adresi, eşikler ve erişilebilirlik tercihleri.
/// Tümü cihazda saklanır; uygulama yeniden açıldığında korunur.
class AppConfig extends ChangeNotifier {
  static const _kServerUrl = 'server_url';
  static const _kApiKey = 'api_key';
  static const _kWarn = 'warn_threshold';
  static const _kCritical = 'critical_threshold';
  static const _kVoiceAlerts = 'voice_alerts';
  static const _kLargeText = 'large_text';

  /// Emülatörde bilgisayarın localhost'u 10.0.2.2 üzerinden görünür.
  String serverUrl = 'http://10.0.2.2:8000';
  String apiKey = '';
  double warnThreshold = 60;
  double criticalThreshold = 80;
  bool voiceAlerts = true;
  bool largeText = true;

  bool _loaded = false;
  bool get loaded => _loaded;

  Uri httpUri(String path) => Uri.parse('$serverUrl$path');

  Uri wsUri(String path, {Map<String, String> query = const {}}) {
    final base = Uri.parse(serverUrl);
    final scheme = base.scheme == 'https' ? 'wss' : 'ws';
    final params = <String, String>{...query};
    if (apiKey.isNotEmpty) params['api_key'] = apiKey;
    return base.replace(scheme: scheme, path: path, queryParameters: params);
  }

  Map<String, String> get authHeaders =>
      apiKey.isEmpty ? <String, String>{} : {'X-API-Key': apiKey};

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    serverUrl = p.getString(_kServerUrl) ?? serverUrl;
    apiKey = p.getString(_kApiKey) ?? apiKey;
    warnThreshold = p.getDouble(_kWarn) ?? warnThreshold;
    criticalThreshold = p.getDouble(_kCritical) ?? criticalThreshold;
    voiceAlerts = p.getBool(_kVoiceAlerts) ?? voiceAlerts;
    largeText = p.getBool(_kLargeText) ?? largeText;
    _loaded = true;
    notifyListeners();
  }

  Future<void> save({
    String? serverUrl,
    String? apiKey,
    double? warnThreshold,
    double? criticalThreshold,
    bool? voiceAlerts,
    bool? largeText,
  }) async {
    final p = await SharedPreferences.getInstance();
    if (serverUrl != null) {
      this.serverUrl = serverUrl.trim().replaceAll(RegExp(r'/+$'), '');
      await p.setString(_kServerUrl, this.serverUrl);
    }
    if (apiKey != null) {
      this.apiKey = apiKey.trim();
      await p.setString(_kApiKey, this.apiKey);
    }
    if (warnThreshold != null) {
      this.warnThreshold = warnThreshold;
      await p.setDouble(_kWarn, warnThreshold);
    }
    if (criticalThreshold != null) {
      this.criticalThreshold = criticalThreshold;
      await p.setDouble(_kCritical, criticalThreshold);
    }
    if (voiceAlerts != null) {
      this.voiceAlerts = voiceAlerts;
      await p.setBool(_kVoiceAlerts, voiceAlerts);
    }
    if (largeText != null) {
      this.largeText = largeText;
      await p.setBool(_kLargeText, largeText);
    }
    notifyListeners();
  }
}
