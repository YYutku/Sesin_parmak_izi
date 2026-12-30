import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/app_config.dart';
import 'core/app_theme.dart';
import 'screens/home_screen.dart';
import 'services/api_client.dart';
import 'services/call_monitor.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final config = AppConfig();
  await config.load();
  runApp(SesinParmakIziApp(config: config));
}

class SesinParmakIziApp extends StatelessWidget {
  const SesinParmakIziApp({super.key, required this.config});

  final AppConfig config;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AppConfig>.value(value: config),
        Provider<ApiClient>(create: (_) => ApiClient(config)),
        ChangeNotifierProvider<CallMonitor>(create: (_) => CallMonitor(config)),
      ],
      child: Consumer<AppConfig>(
        builder: (context, cfg, _) => MaterialApp(
          title: 'sesin_parmak_izi',
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(largeText: cfg.largeText),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(cfg.largeText ? 1.18 : 1.0),
            ),
            child: child!,
          ),
          home: const HomeScreen(),
        ),
      ),
    );
  }
}