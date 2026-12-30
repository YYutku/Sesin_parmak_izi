import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_config.dart';
import '../core/app_theme.dart';
import '../services/api_client.dart';
import '../services/call_audio_accessibility.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with WidgetsBindingObserver {
  late final TextEditingController _urlCtrl;
  late final TextEditingController _keyCtrl;
  final CallAudioAccessibility _callAudioAccessibility =
      CallAudioAccessibility();
  String? _testResult;
  bool _testing = false;
  bool _callAudioEnabled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final cfg = context.read<AppConfig>();
    _urlCtrl = TextEditingController(text: cfg.serverUrl);
    _keyCtrl = TextEditingController(text: cfg.apiKey);
    _refreshCallAudioAccessibility();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _urlCtrl.dispose();
    _keyCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshCallAudioAccessibility();
    }
  }

  Future<void> _refreshCallAudioAccessibility() async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final enabled = await _callAudioAccessibility.isEnabled();
      if (mounted) setState(() => _callAudioEnabled = enabled);
    } catch (_) {
      if (mounted) setState(() => _callAudioEnabled = false);
    }
  }

  Future<void> _openCallAudioAccessibilitySettings() async {
    await _callAudioAccessibility.openSettings();
  }

  Future<void> _testConnection() async {
    setState(() {
      _testing = true;
      _testResult = null;
    });
    await context
        .read<AppConfig>()
        .save(serverUrl: _urlCtrl.text, apiKey: _keyCtrl.text);
    try {
      final health = await context.read<ApiClient>().health();
      if (!mounted) return;
      setState(() => _testResult =
          'Bağlantı başarılı · durum: ${health['status']} · '
          'aktif oturum: ${health['active_sessions']}');
    } catch (e) {
      if (!mounted) return;
      setState(() => _testResult = 'Bağlantı kurulamadı: $e');
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cfg = context.watch<AppConfig>();
    return Scaffold(
      appBar: AppBar(title: const Text('Ayarlar')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          children: [
            const Text('Sunucu',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            TextField(
              controller: _urlCtrl,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Çıkarım servisi adresi',
                hintText: 'http://10.0.2.2:8000',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _keyCtrl,
              decoration: const InputDecoration(
                labelText: 'API anahtarı (zorunlu değil)',
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _testing ? null : _testConnection,
              icon: const Icon(Icons.wifi_tethering_rounded),
              label: Text(_testing ? 'Deneniyor...' : 'Bağlantıyı test et'),
            ),
            if (_testResult != null) ...[
              const SizedBox(height: 10),
              Text(_testResult!, style: const TextStyle(fontSize: 15)),
            ],
            if (defaultTargetPlatform == TargetPlatform.android) ...[
              const Divider(height: 40),
              const Text('Telefon görüşmesinde ses erişimi',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              const Text(
                'Android, görüşme sırasında mikrofonu telefon uygulamasına '
                'öncelikli verebilir. sesin_parmak_izi’ın mikrofon akışını çağrı '
                'sırasında alabilmesi için aşağıdaki Android erişilebilirlik '
                'servisini sizin açmanız gerekir. Servis ekran içeriğini '
                'okumaz; ses, canlı analiz için ayarlı sunucuya gönderilir.',
                style: TextStyle(color: AppColors.muted, height: 1.4),
              ),
              const SizedBox(height: 10),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  _callAudioEnabled ? Icons.check_circle : Icons.info_outline,
                  color: _callAudioEnabled ? AppColors.safe : AppColors.caution,
                ),
                title: Text(_callAudioEnabled ? 'Erişim açık' : 'Erişim kapalı'),
                subtitle: const Text(
                  'Ayarlar ekranında “sesin_parmak_izi çağrı sesi erişimi”ni açın.',
                ),
              ),
              OutlinedButton.icon(
                onPressed: _openCallAudioAccessibilitySettings,
                icon: const Icon(Icons.settings_accessibility),
                label: const Text('Android erişilebilirlik ayarlarını aç'),
              ),
            ],
            const Divider(height: 40),
            const Text('Uyarı eşikleri',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            const Text(
              'Risk skoru bu değerleri aştığında uyarı gösterilir. '
              'Sunucu da aynı eşikleri kullanır.',
              style: TextStyle(color: AppColors.muted),
            ),
            ListTile(
              title:
                  Text('Uyarı eşiği: ${cfg.warnThreshold.toStringAsFixed(0)}'),
              subtitle: Slider(
                value: cfg.warnThreshold,
                min: 30,
                max: 90,
                divisions: 12,
                label: cfg.warnThreshold.toStringAsFixed(0),
                onChanged: (v) => cfg.save(warnThreshold: v),
              ),
            ),
            ListTile(
              title: Text(
                  'Kritik eşik: ${cfg.criticalThreshold.toStringAsFixed(0)}'),
              subtitle: Slider(
                value: cfg.criticalThreshold,
                min: 50,
                max: 99,
                divisions: 7,
                label: cfg.criticalThreshold.toStringAsFixed(0),
                onChanged: (v) => cfg.save(criticalThreshold: v),
              ),
            ),
            const Divider(height: 40),
            const Text('Erişilebilirlik',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            SwitchListTile(
              title: const Text('Sesli uyarı'),
              subtitle: const Text('Risk yükseldiğinde uyarı sesli okunur'),
              value: cfg.voiceAlerts,
              onChanged: (v) => cfg.save(voiceAlerts: v),
            ),
            SwitchListTile(
              title: const Text('Büyük yazı'),
              subtitle: const Text('Tüm ekranlarda yazı boyutunu büyütür'),
              value: cfg.largeText,
              onChanged: (v) => cfg.save(largeText: v),
            ),
            const Divider(height: 40),
            const Text(
              'Gizlilik: ses yalnızca analiz süresince sunucuya aktarılır, '
              'kayıt olarak saklanmaz. Cihazda yalnızca risk skorları tutulur.',
              style: TextStyle(fontSize: 14, color: AppColors.muted, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}
