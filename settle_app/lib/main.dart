import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/config/app_env.dart';
import 'core/router/app_router.dart';
import 'core/services/backend_sync.dart';
import 'core/storage/local_store.dart';
import 'core/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final token = prefs.getString('settle_auth_token');
  final returningUser =
      !AppEnv.isDemoOrTest && token != null && token.isNotEmpty;
  final router = createRouter(initialLocation: returningUser ? '/home' : '/');
  runApp(
    ProviderScope(
      overrides: [sharedPrefsProvider.overrideWithValue(prefs)],
      child: SettleApp(router: router),
    ),
  );
}

class SettleApp extends ConsumerStatefulWidget {
  final GoRouter? router;
  const SettleApp({super.key, this.router});

  @override
  ConsumerState<SettleApp> createState() => _SettleAppState();
}

class _SettleAppState extends ConsumerState<SettleApp> {
  @override
  void initState() {
    super.initState();
    if (AppEnv.backendEnabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(backendSyncProvider).bootstrap();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Settle',
      theme: createAppTheme(),
      routerConfig: widget.router ?? appRouter,
      debugShowCheckedModeBanner: false,
    );
  }
}
