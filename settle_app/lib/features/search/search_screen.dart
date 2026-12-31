import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/config/app_env.dart';
import '../../core/services/api_service.dart';
import '../../core/services/backend_sync.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/figma_onboarding_widgets.dart';
import '../onboarding/onboarding_provider.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  late final TextEditingController _controller;
  Timer? _debounce;
  bool _loading = false;
  String? _error;
  List<Map<String, dynamic>>? _results;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: AppEnv.isDemoOrTest ? 'health card' : '',
    );
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    if (!AppEnv.backendEnabled) {
      setState(() {});
      return;
    }
    _debounce?.cancel();
    final q = value.trim();
    if (q.isEmpty) {
      setState(() {
        _results = null;
        _loading = false;
        _error = null;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () => _runSearch(q));
  }

  Future<void> _runSearch(String q) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final province = provinceCodeFromName(
        ref.read(onboardingProvider).province,
      );
      final res = await ref.read(settleApiProvider).search(q, province: province);
      if (!mounted) return;
      final list = ((res['results'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      setState(() {
        _results = list;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = "Search isn't available right now. Check your connection and try again.";
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = _controller.text.trim();
    final showDemo = AppEnv.isDemoOrTest || (_results == null && query.isEmpty);
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: FigmaSearchBar(
                      controller: _controller,
                      hintText: 'Search tasks, offices, or guides',
                      onChanged: _onQueryChanged,
                      onClear: () {
                        _controller.clear();
                        _onQueryChanged('');
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  InkWell(
                    onTap: () {
                      if (context.canPop()) {
                        context.pop();
                      } else {
                        context.go('/journey');
                      }
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                      child: Text(
                        'Cancel',
                        style: TextStyle(
                          fontFamily: AppTypography.fontBody,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              if (showDemo) ..._buildDemoResults(context),
              if (!showDemo && _loading) ...[
                const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              ],
              if (!showDemo && !_loading && _error != null) ...[
                FigmaNoticeBanner(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _error!,
                        style: AppTypography.body2.copyWith(
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: () => _runSearch(query),
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: const Size(48, 40),
                        ),
                        child: const Text('Try again'),
                      ),
                    ],
                  ),
                ),
              ],
              if (!showDemo && !_loading && _error == null) ..._buildLiveResults(context),
              const SizedBox(height: 28),
              const Center(
                child: Text(
                  "Searches run on Settle's servers in Canada and aren't linked to your profile.",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AppTypography.fontBody,
                    fontSize: 12,
                    height: 1.45,
                    color: AppColors.dark300,
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildDemoResults(BuildContext context) {
    return [
      _buildSectionHeader('Your tasks'),
      const SizedBox(height: 8),
      _buildSearchResultCard(
        title: 'Apply for Ontario health cards',
        subtitle: 'Paperwork · Everyone · not started',
        onTap: () => context.push('/checklists'),
      ),
      const SizedBox(height: 8),
      _buildSearchResultCard(
        title: 'Find a family doctor',
        subtitle: 'Health care · needs your health cards',
        onTap: () => context.push('/tasks/doctor'),
      ),
      const SizedBox(height: 18),
      _buildSectionHeader('Places'),
      const SizedBox(height: 8),
      _buildSearchResultCard(
        leadingIcon: Icons.location_on_rounded,
        title: 'ServiceOntario · [location]',
        subtitle: '2.6 km · Open now',
        onTap: () => context.push('/task-actions/location-detail'),
      ),
      const SizedBox(height: 18),
      _buildSectionHeader('Help & guides'),
      const SizedBox(height: 8),
      _buildSearchResultCard(
        title: 'Gaps in health coverage',
        subtitle: 'Insurance · general information',
        onTap: () => context.push('/stages/stage-insurance'),
      ),
    ];
  }

  List<Widget> _buildLiveResults(BuildContext context) {
    final results = _results ?? const <Map<String, dynamic>>[];
    if (results.isEmpty) {
      return [
        FigmaSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'No results',
                style: AppTypography.h3.copyWith(color: AppColors.mainFont),
              ),
              const SizedBox(height: 6),
              Text(
                'Try a different word, or browse Journey and Explore.',
                style: AppTypography.body2.copyWith(color: AppColors.dark300),
              ),
            ],
          ),
        ),
      ];
    }
    final groups = <String, List<Map<String, dynamic>>>{};
    for (final r in results) {
      final type = (r['type'] ?? 'task').toString();
      groups.putIfAbsent(type, () => []).add(r);
    }
    String headerFor(String type) => switch (type) {
          'task' => 'Your tasks',
          'place' => 'Places',
          'event' => 'Events',
          'guide' => 'Help & guides',
          'pathway' => 'Licensing pathways',
          'offer' => 'Offers',
          _ => 'Results',
        };
    final widgets = <Widget>[];
    groups.forEach((type, items) {
      widgets.add(_buildSectionHeader(headerFor(type)));
      widgets.add(const SizedBox(height: 8));
      for (final item in items) {
        final title = (item['title'] ?? '').toString();
        final subtitle = (item['subtitle'] ?? '').toString();
        widgets.add(_buildSearchResultCard(
          leadingIcon: type == 'place' || type == 'event'
              ? Icons.location_on_rounded
              : null,
          title: title,
          subtitle: subtitle,
          onTap: () {
            final route = (item['route'] ?? item['key'] ?? '').toString();
            switch (type) {
              case 'task':
                context.push('/tasks/${Uri.encodeComponent(route)}');
              case 'place':
                context.push('/explore/places');
              case 'event':
                context.push('/explore/events');
              case 'offer':
                context.push('/explore/offers');
              case 'pathway':
                context.push('/all-professions');
              case 'guide':
                context.push('/help');
            }
          },
        ));
        widgets.add(const SizedBox(height: 8));
      }
      widgets.add(const SizedBox(height: 10));
    });
    return widgets;
  }

  Widget _buildSectionHeader(String title) {
    return Text(
      title.toUpperCase(),
      style: const TextStyle(
        fontFamily: AppTypography.fontBody,
        fontSize: 12,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.6,
        color: AppColors.dark300,
      ),
    );
  }

  Widget _buildSearchResultCard({
    IconData? leadingIcon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return FigmaSurfaceCard(
      radius: 16,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      onTap: onTap,
      child: Row(
        children: [
          if (leadingIcon != null) ...[
            FigmaIconTile(
              icon: leadingIcon,
              iconColor: AppColors.primary,
              backgroundColor: AppColors.dark50,
              size: 40,
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontFamily: AppTypography.fontBody,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppColors.mainFont,
                  ),
                ),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontFamily: AppTypography.fontBody,
                      fontSize: 13,
                      color: AppColors.dark300,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const Icon(
            Icons.chevron_right_rounded,
            color: AppColors.dark200,
          ),
        ],
      ),
    );
  }
}
