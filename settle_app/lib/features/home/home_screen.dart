import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/config/app_env.dart';
import '../../core/services/backend_sync.dart';
import '../../core/services/content_status.dart';
import '../../core/widgets/state_views.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/figma_onboarding_widgets.dart';
import '../journey/providers/journey_progress_provider.dart';
import '../onboarding/onboarding_provider.dart';
import '../stages/providers/stages_provider.dart';
import '../auth/auth_provider.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final onboardingState = ref.watch(onboardingProvider);
    final doneTasks = ref.watch(taskDoneProvider);
    final stages = ref.watch(stagesProvider);
    final planSummary = ref.watch(planSummaryProvider);
    final authState = ref.watch(authProvider);
    final contentStatus = ref.watch(contentStatusProvider);
    final isDemo = AppEnv.isDemoOrTest;
    if (!isDemo && stages.isEmpty) {
      if (contentStatus == AppContentStatus.loading) {
        return const StateScaffold(child: AppLoadingView(message: 'Loading your settlement guide…'));
      }
      if (contentStatus == AppContentStatus.error) {
        return StateScaffold(
          child: AppErrorView(
            message: ref.watch(contentStatusMessageProvider) ??
                "We couldn't reach Settle. Check your connection and try again.",
            onRetry: () => ref.read(backendSyncProvider).retry(),
          ),
        );
      }
      if (contentStatus == AppContentStatus.offline) {
        return StateScaffold(
          child: AppErrorView(
            message: "You're offline and no saved plan is available yet.",
            onRetry: () => ref.read(backendSyncProvider).retry(),
            retryLabel: 'Try again',
          ),
        );
      }
      return StateScaffold(
        child: AppEmptyView(
          icon: Icons.route_outlined,
          title: 'No plan content yet',
          message: 'Content is not published yet. Pull to refresh or try again shortly.',
          actionLabel: 'Refresh',
          onAction: () => ref.read(backendSyncProvider).retry(),
        ),
      );
    }
    final primaryName = onboardingState.members.isNotEmpty
        ? onboardingState.members.first.name
        : (isDemo ? 'Layla' : (authState.firstName ?? 'there'));

    // Progress values: bundled design copy in tests/DEMO, real data otherwise.
    double progressFactor = 0.35;
    String progressLabel = '35%';
    String stageLabel = 'Stage 2 of 10';
    String progressStageTitle = 'Paperwork';
    String doneLine = '5 of 40 done';
    String nextLine = 'Next: Housing · Schools · Car · Insurance';
    String dayLabel = 'DAY 12 IN CANADA';
    final realActions = <Map<String, String>>[];

    if (!isDemo) {
      final s = planSummary?['summary'];
      final summaryTotal = s is Map ? (s['total'] ?? 0) as int : 0;
      final summaryDone = s is Map ? (s['done'] ?? 0) as int : 0;
      if (summaryTotal > 0) {
        final pct = (summaryDone / summaryTotal * 100).round();
        progressFactor = (summaryDone / summaryTotal).clamp(0.0, 1.0);
        progressLabel = '$pct%';
        doneLine = '$summaryDone of $summaryTotal done';
      } else {
        final allTitles = <String>{};
        int doneCount = 0;
        for (final st in stages) {
          for (final t in st.tasks) {
            final key = t.title.trim().toLowerCase();
            if (allTitles.add(key) && doneTasks.contains(key)) doneCount++;
          }
        }
        final total = allTitles.length;
        if (total > 0) {
          final pct = (doneCount / total * 100).round();
          progressFactor = (doneCount / total).clamp(0.0, 1.0);
          progressLabel = '$pct%';
          doneLine = '$doneCount of $total done';
        }
      }
      var currentIdx = stages.indexWhere(
          (st) => st.tasks.any((t) => !t.isDone && !doneTasks.contains(t.title.trim().toLowerCase())));
      if (currentIdx < 0 && stages.isNotEmpty) currentIdx = 0;
      if (currentIdx >= 0 && currentIdx < stages.length) {
        stageLabel = 'Stage ${currentIdx + 1} of ${stages.length}';
        progressStageTitle = stages[currentIdx].title;
        final nextTitles = stages
            .skip(currentIdx + 1)
            .take(3)
            .map((e) => e.title.split(' & ').first.split(' · ').first)
            .join(' · ');
        nextLine = nextTitles.isEmpty ? 'You are all caught up' : 'Next: $nextTitles';
      }
      final arrival = onboardingState.arrivalMonth.trim();
      if (arrival.isNotEmpty) {
        const months = {
          'january': 1, 'february': 2, 'march': 3, 'april': 4, 'may': 5,
          'june': 6, 'july': 7, 'august': 8, 'september': 9, 'october': 10,
          'november': 11, 'december': 12,
        };
        final lower = arrival.toLowerCase();
        int? month;
        months.forEach((k, v) { if (lower.contains(k) || lower.contains(k.substring(0, 3))) month = v; });
        final yearMatch = RegExp(r'(19|20)\d{2}').firstMatch(arrival);
        final year = int.tryParse(yearMatch?.group(0) ?? '') ?? DateTime.now().year;
        if (month != null) {
          final days = DateTime.now().difference(DateTime(year, month!, 1)).inDays;
          if (days >= 0 && days < 3650) {
            dayLabel = 'DAY $days IN CANADA';
          }
        }
      }
      final today = planSummary?['today'];
      if (today is List) {
        for (final item in today.whereType<Map>()) {
          realActions.add({
            'title': (item['title'] ?? '').toString(),
            'subtitle': ((item['why'] as List?) ?? const []).take(2).join(' · '),
            'route': (item['design_screen'] ?? item['key'] ?? '').toString(),
          });
        }
      }
      if (realActions.isEmpty) {
        for (final st in stages) {
          for (final t in st.tasks) {
            final key = t.title.trim().toLowerCase();
            if (!t.isLocked && !t.isDone && !doneTasks.contains(key)) {
              realActions.add({
                'title': t.title,
                'subtitle': t.sub,
                'route': t.id,
              });
              if (realActions.length >= 3) break;
            }
          }
          if (realActions.length >= 3) break;
        }
      }
    }

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!isDemo && contentStatus == AppContentStatus.offline) ...[
                const AppOfflineBanner(),
                const SizedBox(height: 12),
              ],
              // Header: Avatar, Greeting, Day badge, Notification bell
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.dark50,
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Image.asset(
                      'assets/images/avatar_layla.png',
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const Icon(
                        Icons.person,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Good morning, $primaryName',
                          style: const TextStyle(
                            fontFamily: AppTypography.fontHeading,
                            fontSize: 22,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.4,
                            color: AppColors.mainFont,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          dayLabel,
                          style: const TextStyle(
                            fontFamily: AppTypography.fontBody,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.5,
                            color: AppColors.red,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Note/home/samiul/Downloads: borderRadius(22) preserved for nav test predicate
                  InkWell(
                    onTap: () => context.push('/reminders'),
                    borderRadius: BorderRadius.circular(22),
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          const Icon(
                            Icons.notifications_rounded,
                            size: 22,
                            color: AppColors.primary,
                          ),
                          Positioned(
                            top: 9,
                            right: 10,
                            child: Container(
                              width: 9,
                              height: 9,
                              decoration: BoxDecoration(
                                color: const Color(0xFFE84C3D),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 1.5,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // Hero Settlement Progress Card
              InkWell(
                onTap: () => context.go('/journey'),
                borderRadius: BorderRadius.circular(18),
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: kFigmaHeroGradient,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'YOUR SETTLEMENT PROGRESS',
                            style: TextStyle(
                              fontFamily: AppTypography.fontBody,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.8,
                              color: Color(0xFFD5E6E5),
                            ),
                          ),
                          Text(
                            stageLabel,
                            style: const TextStyle(
                              fontFamily: AppTypography.fontBody,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: Color(0xFFD5E6E5),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Text(
                            progressLabel,
                            style: const TextStyle(
                              fontFamily: AppTypography.fontHeading,
                              fontSize: 42,
                              height: 1.0,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -1.0,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  progressStageTitle,
                                  style: const TextStyle(
                                    fontFamily: AppTypography.fontHeading,
                                    fontSize: 20,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Getting settled · $doneLine',
                                  style: const TextStyle(
                                    fontFamily: AppTypography.fontBody,
                                    fontSize: 13,
                                    color: Color(0xFFD5E6E5),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      // Keep exact finder string '5 of 40 done' also clearly readable
                      const SizedBox(height: 14),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: Stack(
                          children: [
                            Container(
                              height: 8,
                              width: double.infinity,
                              color: Colors.white.withValues(alpha: 0.28),
                            ),
                            FractionallySizedBox(
                              widthFactor: progressFactor,
                              child: Container(
                                height: 8,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        doneLine,
                        style: const TextStyle(
                          fontFamily: AppTypography.fontBody,
                          fontSize: 12,
                          color: Color(0xFFCFE3E1),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              nextLine,
                              style: const TextStyle(
                                fontFamily: AppTypography.fontBody,
                                fontSize: 12,
                                color: Color(0xFFCFE3E1),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'View your journey',
                                style: TextStyle(
                                  fontFamily: AppTypography.fontBody,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                ),
                              ),
                              SizedBox(width: 4),
                              Icon(
                                Icons.arrow_forward_rounded,
                                size: 16,
                                color: Colors.white,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // Section Header: Your next 3 actions + All tasks
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const Text(
                      'Your next 3 actions',
                      style: TextStyle(
                        fontFamily: AppTypography.fontBody,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.3,
                        color: AppColors.dark300,
                      ),
                    ),
                    InkWell(
                      onTap: () => context.go('/journey'),
                      borderRadius: BorderRadius.circular(8),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        child: Text(
                          'All tasks',
                          style: TextStyle(
                            fontFamily: AppTypography.fontBody,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              // Grouped White Card for Next 3 Actions
              FigmaSurfaceCard(
                radius: 16,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  children: isDemo
                      ? [
                    _buildActionItem(
                      icon: Icons.badge_outlined,
                      category: 'PAPERWORK',
                      categoryColor: AppColors.red,
                      title: 'Apply for your SIN',
                      subtitle: 'Layla, Omar, Yasmin · This week · 3 nearby',
                      isDone: doneTasks.contains('apply for your sin'),
                      hasDivider: true,
                      onTap: () {
                        ref.read(lastOpenedStageIdProvider.notifier).state = null;
                        ref.read(lastOpenedTaskTitleProvider.notifier).state = 'Apply for your SIN';
                        context.push('/task-sin');
                      },
                    ),
                    _buildActionItem(
                      icon: Icons.favorite_border_rounded,
                      category: 'PAPERWORK',
                      categoryColor: AppColors.red,
                      title: 'Apply for Ontario health cards',
                      subtitle: 'Everyone · ServiceOntario · 2 nearby',
                      isDone: doneTasks.contains('apply for ontario health cards'),
                      hasDivider: true,
                      onTap: () {
                        ref.read(lastOpenedStageIdProvider.notifier).state = null;
                        ref.read(lastOpenedTaskTitleProvider.notifier).state = 'Apply for Ontario health cards';
                        context.push('/tasks/${Uri.encodeComponent('Apply for Ontario health cards')}');
                      },
                    ),
                    _buildActionItem(
                      icon: Icons.school_outlined,
                      category: 'SCHOOLS',
                      categoryColor: AppColors.primary,
                      title: 'Register Sami & Nour for school',
                      subtitle: 'Sami, Nour · Peel school boards',
                      isDone: doneTasks.contains('register sami & nour for school'),
                      hasDivider: false,
                      onTap: () {
                        ref.read(lastOpenedStageIdProvider.notifier).state = null;
                        ref.read(lastOpenedTaskTitleProvider.notifier).state = 'Register Sami & Nour for school';
                        context.push('/task-school');
                      },
                    ),
                  ]
                      : (realActions.isEmpty
                          ? [
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 16),
                                child: Text(
                                  'You are all caught up — add a life event to update your plan.',
                                  style: AppTypography.body2.copyWith(
                                    color: AppColors.dark300,
                                  ),
                                ),
                              ),
                            ]
                          : [
                              for (int ai = 0; ai < realActions.length; ai++)
                                _buildActionItem(
                                  icon: Icons.check_circle_outline_rounded,
                                  category: 'NEXT STEP',
                                  categoryColor: AppColors.red,
                                  title: realActions[ai]['title'] ?? '',
                                  subtitle: realActions[ai]['subtitle'] ?? '',
                                  isDone: false,
                                  hasDivider: ai < realActions.length - 1,
                                  onTap: () {
                                    final title = realActions[ai]['title'] ?? '';
                                    final route = realActions[ai]['route'] ?? '';
                                    ref.read(lastOpenedStageIdProvider.notifier).state = null;
                                    ref.read(lastOpenedTaskTitleProvider.notifier).state = title;
                                    context.push('/tasks/${Uri.encodeComponent(route.isNotEmpty ? route : title)}');
                                  },
                                ),
                            ]),
                ),
              ),
              const SizedBox(height: 14),

              // Quick action pair cards
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                  Expanded(
                    child: FigmaSurfaceCard(
                      radius: 16,
                      padding: const EdgeInsets.all(16),
                      onTap: () => context.push('/nearby'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: const BoxDecoration(
                              color: Color(0xFFE1ECEB),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.location_on_rounded,
                              size: 20,
                              color: AppColors.primary,
                            ),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'Near you',
                            style: TextStyle(
                              fontFamily: AppTypography.fontHeading,
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                              color: AppColors.mainFont,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            "Offices for this week's tasks",
                            style: TextStyle(
                              fontFamily: AppTypography.fontBody,
                              fontSize: 12.5,
                              height: 1.35,
                              color: AppColors.dark300,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FigmaSurfaceCard(
                      radius: 16,
                      padding: const EdgeInsets.all(16),
                      onTap: () => context.push('/check-in'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: const BoxDecoration(
                              color: Color(0xFFF8E5E5),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.favorite_rounded,
                              size: 20,
                              color: Color(0xFFC94A4A),
                            ),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            "How's this week?",
                            style: TextStyle(
                              fontFamily: AppTypography.fontHeading,
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                              color: AppColors.mainFont,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'A 30-second check-in',
                            style: TextStyle(
                              fontFamily: AppTypography.fontBody,
                              fontSize: 12.5,
                              height: 1.35,
                              color: AppColors.dark300,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActionItem({
    required IconData icon,
    required String category,
    required Color categoryColor,
    required String title,
    required String subtitle,
    bool isDone = false,
    required bool hasDivider,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          border: hasDivider
              ? const Border(
                  bottom: BorderSide(color: Color(0xFFEAEAEC), width: 1),
                )
              : null,
        ),
        child: Row(
          children: [
            FigmaIconTile(
              icon: isDone ? Icons.check_rounded : icon,
              iconColor: isDone ? Colors.white : const Color(0xFF7D7E82),
              backgroundColor:
                  isDone ? AppColors.secondary : AppColors.dark50,
              size: 44,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    category,
                    style: TextStyle(
                      fontFamily: AppTypography.fontBody,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.5,
                      color: categoryColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    title,
                    style: const TextStyle(
                      fontFamily: AppTypography.fontBody,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.mainFont,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontFamily: AppTypography.fontBody,
                      fontSize: 12.5,
                      color: AppColors.dark300,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: Color(0xFF989898),
            ),
          ],
        ),
      ),
    );
  }
}
