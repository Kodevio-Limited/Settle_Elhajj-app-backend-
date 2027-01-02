import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/services/backend_sync.dart';
import '../../core/services/content_status.dart';
import '../../core/widgets/state_views.dart';
import '../../core/services/pathway_mapper.dart';
import '../../core/config/app_env.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/figma_onboarding_widgets.dart';
import 'pathway_data.dart';

/// Data-driven pathway template for all 33 regulated occupations (S22).
class RegulatedPathwayScreen extends ConsumerStatefulWidget {
  final String routePath;
  final String? remoteKey;

  const RegulatedPathwayScreen({
    super.key,
    required this.routePath,
    this.remoteKey,
  });

  @override
  ConsumerState<RegulatedPathwayScreen> createState() =>
      _RegulatedPathwayScreenState();
}

class _RegulatedPathwayScreenState
    extends ConsumerState<RegulatedPathwayScreen> {
  final Set<int> _checkedSteps = {};

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(contentStatusProvider);
    RegulatedOccupation? occ = AppEnv.isDemoOrTest
        ? regulatedOccupationByPath[widget.routePath]
        : null;
    final remote = ref.watch(pathwaysRemoteProvider);
    if (!AppEnv.isDemoOrTest && remote == null) {
      if (status == AppContentStatus.loading) {
        return const StateScaffold(child: AppLoadingView(message: 'Loading pathway…'));
      }
      if (status == AppContentStatus.error) {
        return StateScaffold(
          child: AppErrorView(
            message: ref.watch(contentStatusMessageProvider) ??
                "We couldn't load this pathway. Check your connection and try again.",
            onRetry: () => ref.read(backendSyncProvider).retry(),
          ),
        );
      }
      return StateScaffold(
        child: AppEmptyView(
          icon: Icons.work_off_outlined,
          title: 'Pathway unavailable',
          message: 'This pathway is not published yet.',
          actionLabel: 'Refresh',
          onAction: () => ref.read(backendSyncProvider).retry(),
        ),
      );
    }
    if (remote != null && remote.isNotEmpty && AppEnv.backendEnabled) {
      final fromRemote = remoteOccupationFor(
        remote,
        widget.routePath,
        remoteKey: widget.remoteKey,
      );
      if (fromRemote != null) occ = fromRemote;
    }
    if (occ == null && !AppEnv.isDemoOrTest) {
      return StateScaffold(
        child: AppEmptyView(
          icon: Icons.search_off_rounded,
          title: 'Pathway not found',
          message: 'This occupation pathway is not available or not published.',
          actionLabel: 'All regulated jobs',
          onAction: () => context.push('/all-professions'),
        ),
      );
    }
    if (occ == null) {
      return Scaffold(
        backgroundColor: AppColors.bg,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FigmaSubPageHeader(onBack: () => context.canPop() ? context.pop() : context.go("/home"), title: 'Licensing pathway'),
                const SizedBox(height: 24),
                FigmaNoticeBanner(
                  isWarmAlert: true,
                  child: Text('No pathway found for ${widget.routePath}.'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final RegulatedOccupation occFinal = occ;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            FigmaSubPageHeader(onBack: () => context.canPop() ? context.pop() : context.go("/home"), title: occFinal.title),
            const SizedBox(height: 16),
            FigmaSurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    occFinal.category.label,
                    style: AppTypography.caption1.copyWith(
                      color: AppColors.secondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Regulator: ${occFinal.regulator}',
                    style: AppTypography.h5.copyWith(
                      color: AppColors.mainFont,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Estimated timeline: ${occFinal.timeline}',
                    style: AppTypography.body2.copyWith(
                      color: AppColors.dark300,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Typical licensing steps',
              style: AppTypography.h5.copyWith(
                color: AppColors.mainFont,
              ),
            ),
            const SizedBox(height: 10),
            ...List.generate(occFinal.steps.length, (i) {
              final done = _checkedSteps.contains(i);
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: FigmaSurfaceCard(
                  onTap: () => setState(() {
                    if (done) {
                      _checkedSteps.remove(i);
                    } else {
                      _checkedSteps.add(i);
                    }
                  }),
                  child: Row(
                    children: [
                      Icon(
                        done
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked_rounded,
                        color: done ? AppColors.secondary : AppColors.dark200,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          '${i + 1}. ${occFinal.steps[i]}',
                          style: AppTypography.body2.copyWith(
                            color: AppColors.mainFont,
                            decoration:
                                done ? TextDecoration.lineThrough : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
            const SizedBox(height: 8),
            FigmaSoftOutlineButton(
              label: 'All regulated jobs',
              onPressed: () => context.push('/all-professions'),
            ),
            const SizedBox(height: 16),
            Text(
              'Official source: provincial regulatory body · General information, not legal advice.',
              style: AppTypography.caption1.copyWith(color: AppColors.dark200),
            ),
          ],
        ),
      ),
    );
  }
}
