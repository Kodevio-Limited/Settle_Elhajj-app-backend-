import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/backend_sync.dart';
import '../services/content_status.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import 'figma_onboarding_widgets.dart';
import 'settle_button.dart';

/// Shared loading view (skeleton-like) for backend-backed screens.
class AppLoadingView extends StatelessWidget {
  final String message;
  const AppLoadingView({super.key, this.message = 'Loading…'});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.primary),
            ),
            const SizedBox(height: 14),
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppTypography.body2.copyWith(color: AppColors.dark300),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shared empty state with icon, plain message and optional action.
class AppEmptyView extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  const AppEmptyView({
    super.key,
    this.icon = Icons.inbox_outlined,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(color: AppColors.dark50, shape: BoxShape.circle),
              child: Icon(icon, size: 28, color: AppColors.dark300),
            ),
            const SizedBox(height: 16),
            Text(title, textAlign: TextAlign.center, style: AppTypography.h4.copyWith(color: AppColors.primary)),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center, style: AppTypography.body2.copyWith(color: AppColors.dark300)),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 18),
              FigmaSoftOutlineButton(label: actionLabel!, onPressed: onAction),
            ],
          ],
        ),
      ),
    );
  }
}

/// Shared error state with retry button.
class AppErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  final String retryLabel;
  const AppErrorView({
    super.key,
    required this.message,
    required this.onRetry,
    this.retryLabel = 'Try again',
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(color: Color(0xFFFDEBEC), shape: BoxShape.circle),
              child: const Icon(Icons.wifi_off_rounded, size: 28, color: AppColors.red),
            ),
            const SizedBox(height: 16),
            Text('Something went wrong', textAlign: TextAlign.center, style: AppTypography.h4.copyWith(color: AppColors.primary)),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center, style: AppTypography.body2.copyWith(color: AppColors.dark300)),
            const SizedBox(height: 18),
            SizedBox(
              width: 180,
              child: SettleButton(label: retryLabel, onPressed: onRetry),
            ),
          ],
        ),
      ),
    );
  }
}

/// Small inline offline strip shown above cached content.
class AppOfflineBanner extends StatelessWidget {
  final String message;
  const AppOfflineBanner({super.key, this.message = "You're offline. Showing saved content."});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(color: const Color(0xFFF8E5E5), borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          const Icon(Icons.cloud_off_rounded, size: 18, color: AppColors.red),
          const SizedBox(width: 8),
          Expanded(child: Text(message, style: AppTypography.caption1.copyWith(color: AppColors.primary, fontWeight: FontWeight.w600))),
        ],
      ),
    );
  }
}

/// Full-screen scaffold wrapping loading/empty/error states with safe area.
class StateScaffold extends StatelessWidget {
  final Widget child;
  const StateScaffold({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(child: Center(child: child)),
    );
  }
}

/// Watches content status providers and displays loading/error/empty/offline gate.
class ContentStateGate extends ConsumerWidget {
  final Widget Function(BuildContext context) builder;
  final bool requireNonEmptyStages;
  const ContentStateGate({super.key, required this.builder, this.requireNonEmptyStages = true});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(contentStatusProvider);
    final message = ref.watch(contentStatusMessageProvider);
    final sync = ref.read(backendSyncProvider);
    if (status == AppContentStatus.loading) {
      return const StateScaffold(child: AppLoadingView(message: 'Loading your settlement guide…'));
    }
    if (status == AppContentStatus.error) {
      return StateScaffold(
        child: AppErrorView(
          message: message ?? "We couldn't load your data. Check your connection and try again.",
          onRetry: () => sync.retry(),
        ),
      );
    }
    return builder(context);
  }
}
