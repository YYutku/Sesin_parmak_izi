import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_config.dart';
import '../services/api_client.dart';
import 'live_call_screen.dart';
import 'settings_screen.dart';

class _HomeTone {
  static const background = Color(0xFF19171B);
  static const foreground = Color(0xFFF5F1F4);
  static const muted = Color(0xFFB6AEB8);
  static const line = Color(0xFF423A45);
  static const rose = Color(0xFFD28BA4);
  static const lilac = Color(0xFFB8A5C8);
  static const online = Color(0xFF9DB69C);
  static const offline = Color(0xFFD28BA4);
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _serverStatus = 'Sunucu durumu kontrol ediliyor...';
  bool _serverOk = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkServer());
  }

  Future<void> _checkServer() async {
    final api = context.read<ApiClient>();
    setState(() => _serverStatus = 'Sunucu durumu kontrol ediliyor...');
    try {
      final health = await api.health();
      final model = (health['model'] as Map?)?.cast<String, dynamic>() ?? {};
      if (!mounted) return;
      setState(() {
        _serverOk = health['status'] == 'ok';
        _serverStatus = _serverOk
            ? 'Koruma hazır · ${model['device'] ?? 'model yüklü'}'
            : 'Sunucuya bağlanıldı ama model yüklenemedi';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _serverOk = false;
        _serverStatus = 'Sunucuya ulaşılamıyor · Ayarlardan adresi kontrol edin';
      });
    }
  }

  void _open(Widget screen) {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => screen))
        .then((_) => _checkServer());
  }

  Widget _option({
    required IconData icon,
    required Color accent,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        splashColor: accent.withOpacity(0.10),
        highlightColor: accent.withOpacity(0.05),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 19),
          child: Row(
            children: [
              Container(
                width: 2,
                height: 35,
                decoration: BoxDecoration(
                  color: accent.withOpacity(0.8),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 14),
              Icon(icon, color: accent, size: 25),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(
                            color: _HomeTone.foreground,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2)),
                    const SizedBox(height: 4),
                    Text(subtitle,
                        style: const TextStyle(
                            color: _HomeTone.muted, fontSize: 13, height: 1.3)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.arrow_forward_ios_rounded,
                  color: accent.withOpacity(0.85), size: 16),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cfg = context.watch<AppConfig>();
    return Scaffold(
      backgroundColor: _HomeTone.background,
      appBar: AppBar(
        backgroundColor: _HomeTone.background,
        foregroundColor: _HomeTone.foreground,
        elevation: 0,
        toolbarHeight: 54,
        title: const Text(''),
        actions: [
          IconButton(
            tooltip: 'Ayarlar',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => _open(const SettingsScreen()),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 64),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.shield_rounded,
                      size: 19, color: _HomeTone.rose),
                  const SizedBox(width: 8),
                  Text(
                    'AKILLI ÇAĞRI GÜVENLİĞİ',
                    style: TextStyle(
                      color: _HomeTone.rose.withOpacity(0.95),
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 2.0,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 11),
              const Text(
                'sesin_parmak_izi',
                style: TextStyle(
                  color: _HomeTone.foreground,
                  fontSize: 35,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1.2,
                  height: 1.05,
                ),
              ),
              const SizedBox(height: 11),
              const Text(
                'Aramalarınızdaki yapay sesi ve dolandırıcılık işaretlerini '
                'tek bir yerden takip edin.',
                style: TextStyle(
                    color: _HomeTone.muted, fontSize: 15, height: 1.45),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: _serverOk ? _HomeTone.online : _HomeTone.offline,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _serverStatus,
                      style: const TextStyle(
                          color: _HomeTone.muted, fontSize: 12, height: 1.3),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Sunucu durumunu yenile',
                    onPressed: _checkServer,
                    icon: const Icon(Icons.refresh_rounded,
                        color: _HomeTone.lilac, size: 21),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              const Divider(height: 1, color: _HomeTone.line),
              const SizedBox(height: 21),
              const Text(
                'Ne yapmak istersiniz?',
                style: TextStyle(
                  color: _HomeTone.foreground,
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 2),
              _option(
                icon: Icons.graphic_eq_rounded,
                accent: _HomeTone.rose,
                title: 'Görüşmeyi koru',
                subtitle: 'Canlı ses ve konuşma riskini analiz et',
                onTap: () => _open(const LiveCallScreen()),
              ),
              const Divider(height: 1, color: _HomeTone.line),
              const SizedBox(height: 25),
              const Row(
                children: [
                  Icon(Icons.auto_awesome_rounded,
                      size: 17, color: _HomeTone.rose),
                  SizedBox(width: 9),
                  Text(
                    'Değerlendirme',
                    style: TextStyle(
                        color: _HomeTone.foreground,
                        fontSize: 14,
                        fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Padding(
                padding: EdgeInsets.only(left: 26),
                child: Text(
                  'Sesin yapay olup olmadığı ve konuşma içeriğindeki dolandırıcılık '
                  'işaretleri ayrı ayrı analiz edilir.',
                  style: TextStyle(
                      color: _HomeTone.muted, fontSize: 13, height: 1.45),
                ),
              ),
              const SizedBox(height: 26),
              Text(
                cfg.serverUrl,
                style: const TextStyle(
                    color: _HomeTone.muted, fontSize: 11, letterSpacing: 0.2),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
