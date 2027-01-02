import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../data/explore_figma_data.dart';
import '../config/app_env.dart';
import '../services/backend_sync.dart';
import '../services/content_status.dart';
import '../widgets/state_views.dart';
import '../services/explore_mapper.dart';
import '../../features/explore/explore_screen.dart';
import '../../features/explore/screens/explore_detail_templates.dart';
import '../../features/explore/screens/explore_list_screens.dart';

/// Resolves Explore list/detail routes from backend data when available,
/// falling back to the bundled design data offline / in tests.
class ExploreRouteScreen extends ConsumerWidget {
  final String id;
  const ExploreRouteScreen({super.key, required this.id});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final remote = ref.watch(exploreRemoteProvider);
    final status = ref.watch(contentStatusProvider);
    if (!AppEnv.isDemoOrTest) {
      if (remote == null && status == AppContentStatus.loading) {
        return const StateScaffold(child: AppLoadingView(message: 'Loading explore…'));
      }
      if (remote == null && status == AppContentStatus.error) {
        return StateScaffold(
          child: AppErrorView(
            message: ref.watch(contentStatusMessageProvider) ??
                "We couldn't load Explore right now. Check your connection and try again.",
            onRetry: () => ref.read(backendSyncProvider).retry(),
          ),
        );
      }
      if (remote == null) {
        return StateScaffold(
          child: AppEmptyView(
            icon: Icons.explore_off_outlined,
            title: 'Nothing to explore yet',
            message: 'Places, events and offers are not published yet.',
            actionLabel: 'Try again',
            onAction: () => ref.read(backendSyncProvider).retry(),
          ),
        );
      }
      final listPage = kExploreListPages[id];
      if (listPage != null) {
        final mapped = buildRemoteList(remote, id, listPage);
        if (mapped != null) return _withOfflineBanner(status, ExploreListTemplateScreen(page: mapped));
      } else {
        final mapped = buildRemoteDetail(remote, id);
        if (mapped != null) return _withOfflineBanner(status, ExploreDetailTemplateScreen(data: mapped));
      }
      return StateScaffold(
        child: AppEmptyView(
          icon: Icons.search_off_rounded,
          title: 'Not found',
          message: 'This explore item is no longer available or not published.',
          actionLabel: 'Back to Explore',
          onAction: () => context.go('/explore'),
        ),
      );
    }
    final listPage = kExploreListPages[id];
    if (listPage != null) {
      if (remote != null) {
        final mapped = buildRemoteList(remote, id, listPage);
        if (mapped != null) return ExploreListTemplateScreen(page: mapped);
      }
      return ExploreListTemplateScreen(page: listPage);
    }
    if (remote != null) {
      final mapped = buildRemoteDetail(remote, id);
      if (mapped != null) return ExploreDetailTemplateScreen(data: mapped);
    }
    final detailPage = kExploreDetailPages[id] ?? kExploreDetailPages['fun-skate']!;
    return ExploreDetailTemplateScreen(data: detailPage);
  }

  Widget _withOfflineBanner(AppContentStatus status, Widget child) {
    if (status != AppContentStatus.offline) return child;
    return Stack(children: [
      child,
      const Positioned(top: 52, left: 16, right: 16, child: SafeArea(child: AppOfflineBanner())),
    ]);
  }
}

final List<RouteBase> exploreBranchRoutes = [
  GoRoute(
    path: '/explore',
    name: 'explore',
    builder: (context, state) => const ExploreScreen(),
  ),
  GoRoute(
    path: '/explore-saved',
    name: 'exploreSaved',
    builder: (context, state) => const ExploreSavedScreen(),
  ),
  GoRoute(
    path: '/explore-city',
    name: 'exploreCity',
    builder: (context, state) => const ExploreCityScreen(),
  ),
  GoRoute(
    path: '/explore/:id',
    name: 'exploreItemDetail',
    builder: (context, state) {
      final id = state.pathParameters['id'] ?? 'events';
      return ExploreRouteScreen(id: id);
    },
  ),
];
