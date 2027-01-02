import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/app_env.dart';

enum AppContentStatus { loading, ready, error, offline }

/// Status of the backend-backed content used by the main app screens.
final contentStatusProvider = StateProvider<AppContentStatus>((ref) {
  return AppEnv.isDemoOrTest ? AppContentStatus.ready : AppContentStatus.loading;
});

final contentStatusMessageProvider = StateProvider<String?>((ref) => null);
