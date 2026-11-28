// YumikoToysRR for NIO · 安卓版（Flutter 重写自 iOS SwiftUI 版本）
// 应用根路由：启动动画 → 主看板 / 配置页

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/services/credential_push_server.dart';
import 'core/services/credential_store.dart';
import 'core/services/nio_service.dart';
import 'core/theme/anime_theme_token.dart';
import 'views/boot/energy_boot_view.dart';
import 'views/config/nio_config_view.dart';
import 'views/dashboard/nio_dashboard_view.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(statusBarColor: Colors.transparent));
  await CredentialStore.shared.load();
  await NioService.shared.warmup();
  // 局域网凭证直推：按上次开关状态恢复监听 8997
  await CredentialPushServer.shared.startupFromPrefs();
  runApp(const NioDashApp());
}

class NioDashApp extends StatelessWidget {
  const NioDashApp({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([AnimeThemeService.shared, NioService.shared, CredentialStore.shared]),
      builder: (context, _) {
        final token = AnimeThemeService.shared.currentToken;
        return MaterialApp(
          title: 'YumikoToysRR for NIO',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            useMaterial3: true,
            brightness: token.isDark ? Brightness.dark : Brightness.light,
            colorScheme: ColorScheme.fromSeed(
              seedColor: hexColor(token.accentColor),
              brightness: token.isDark ? Brightness.dark : Brightness.light,
            ),
            scaffoldBackgroundColor: hexColor(token.backgroundPrimary),
            appBarTheme: AppBarTheme(
              backgroundColor: Colors.transparent,
              surfaceTintColor: Colors.transparent,
            ),
          ),
          home: const _RootGate(),
        );
      },
    );
  }
}

class _RootGate extends StatefulWidget {
  const _RootGate();

  @override
  State<_RootGate> createState() => _RootGateState();
}

class _RootGateState extends State<_RootGate> {
  bool _booted = false;

  @override
  Widget build(BuildContext context) {
    if (!_booted) {
      return EnergyBootView(onDone: () => setState(() => _booted = true));
    }
    return const _HomeShell();
  }
}

class _HomeShell extends StatelessWidget {
  const _HomeShell();

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([NioService.shared, CredentialStore.shared]),
      builder: (context, _) {
        final service = NioService.shared;
        return NioDashboardView(
          service: service,
          onOpenConfig: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const NioConfigView()),
            );
          },
          onRefresh: () => service.refreshAll(force: true, announce: true),
        );
      },
    );
  }
}
