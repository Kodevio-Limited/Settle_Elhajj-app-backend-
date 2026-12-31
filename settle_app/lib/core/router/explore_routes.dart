import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../data/explore_figma_data.dart';
import '../services/backend_sync.dart';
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
