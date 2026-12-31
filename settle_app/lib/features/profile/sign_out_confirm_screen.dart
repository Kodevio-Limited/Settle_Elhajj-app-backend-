import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/services/runtime_access.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/figma_onboarding_widgets.dart';
import '../auth/auth_provider.dart';
import '../explore/providers/explore_providers.dart';
import '../journey/providers/journey_progress_provider.dart';
import '../onboarding/onboarding_provider.dart';
import '../reminders/providers/calendar_provider.dart';
import '../stages/providers/stages_provider.dart';
import '../../core/widgets/settle_button.dart';

class SignOutConfirmScreen extends StatelessWidget {
  const SignOutConfirmScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.dark400,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: FigmaSurfaceCard(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Sign out of Settle?',
                    textAlign: TextAlign.center,
                    style: AppTypography.h5.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Your plan stays saved. Reminders on this iPhone will stop until you sign in again.',
                    textAlign: TextAlign.center,
                    style: AppTypography.body2.copyWith(
                      height: 1.45,
                      color: AppColors.dark300,
                    ),
                  ),
                  const SizedBox(height: 18),
                  SettleButton(
                    label: 'Sign out',
                    onPressed: () async {
                      final container = tryReadContainer(context);
                      if (container != null) {
                        await container.read(authProvider.notifier).logout();
                        container.read(onboardingProvider.notifier).resetForNewUser();
                        container.read(taskDoneProvider.notifier).clear();
                        container.read(taskMemberDoneProvider.notifier).clear();
                        container.read(taskCompletionDateProvider.notifier).clear();
                        container.read(stageDoneProvider.notifier).clear();
                        container.read(exploreSavedProvider.notifier).clear();
                        container.read(calendarEventsProvider.notifier).clear();
                        container.read(planSummaryProvider.notifier).state = null;
                        container.read(stagesProvider.notifier).resetToLocal();
                      }
                      if (!context.mounted) return;
                      context.go('/');
                    },
                  ),
                  const SizedBox(height: 8),
                  FigmaSoftOutlineButton(
                    label: 'Cancel',
                    onPressed: () {
                      if (context.canPop()) {
                        context.pop();
                      } else {
                        context.go('/settings');
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
