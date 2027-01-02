import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart' hide Path;
import '../../core/config/app_env.dart';
import '../../core/services/api_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/map_launcher.dart';
import '../../core/widgets/figma_onboarding_widgets.dart';

class NearbyScreen extends ConsumerStatefulWidget {
  final String taskTitle;

  const NearbyScreen({
    super.key,
    this.taskTitle = 'Apply for your SIN',
  });

  @override
  ConsumerState<NearbyScreen> createState() => _NearbyScreenState();
}

class _NearbyScreenState extends ConsumerState<NearbyScreen> {
  int _selectedCategoryIndex = 0;
  final List<String> _categories = [
    'Service Canada',
    'ServiceOntario',
    'DriveTest',
    'Settlement',
  ];
  List<Map<String, dynamic>> _remoteLocations = const [];
  bool _loadingRemote = false;
  bool _remoteError = false;

  @override
  void initState() {
    super.initState();
    if (AppEnv.backendEnabled) {
      Future.microtask(_loadNearby);
    }
  }

  Future<void> _loadNearby() async {
    setState(() {
      _loadingRemote = true;
      _remoteError = false;
    });
    try {
      final res = await ref.read(settleApiProvider).fetchNearby();
      if (!mounted) return;
      setState(() {
        _remoteLocations = res
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _loadingRemote = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingRemote = false;
        _remoteError = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Figma Sub-Page Header
              FigmaSubPageHeader(
                title: 'Near you',
                onBack: () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/home');
                  }
                },
              ),
              const SizedBox(height: 4),
              Text(
                'For: ${widget.taskTitle}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: AppTypography.fontBody,
                  fontSize: 13,
                  color: AppColors.dark300,
                ),
              ),
              const SizedBox(height: 14),

              // Category Filter Pills
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: List.generate(_categories.length, (idx) {
                    final isSelected = idx == _selectedCategoryIndex;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: InkWell(
                        onTap: () {
                          setState(() {
                            _selectedCategoryIndex = idx;
                          });
                        },
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          height: 38,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? AppColors.primary
                                : AppColors.dark50,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            _categories[idx],
                            style: TextStyle(
                              fontFamily: AppTypography.fontBody,
                              fontSize: 13.5,
                              fontWeight: isSelected
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: isSelected
                                  ? Colors.white
                                  : AppColors.dark300,
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),
              const SizedBox(height: 14),

              // Interactive Map Card / list
              if (AppEnv.isDemoOrTest) ...[
                const InteractiveMapPreview(
                  height: 220,
                  query: 'Service Canada Mississauga',
                  center: LatLng(43.5890, -79.6441),
                  mapPins: [
                    MapPinData(
                      label: '1',
                      title: 'Service Canada Centre · Mississauga City Centre',
                      position: LatLng(43.5918, -79.6422),
                    ),
                    MapPinData(
                      label: '2',
                      title: 'ServiceOntario · Square One',
                      position: LatLng(43.5931, -79.6468),
                    ),
                    MapPinData(
                      label: '3',
                      title: 'Settlement Agency · Burnhamthorpe Rd W',
                      position: LatLng(43.5855, -79.6410),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Expanded(
                  child: ListView(
                    children: [
                      _buildLocationCard(
                        context,
                        num: '1',
                        title: 'Service Canada Centre · Mississauga',
                        sub: '2.1 km · Open now · closes [TIME]',
                        tag: 'Step-free entrance · verified [DATE]',
                        onDetailsTap: () => context.push('/location-detail'),
                      ),
                      const SizedBox(height: 12),
                      _buildLocationCard(
                        context,
                        num: '2',
                        title: 'Service Canada Centre · Brampton',
                        sub: '8.6 km · Open now · closes [TIME]',
                        onDetailsTap: () => context.push('/location-detail'),
                      ),
                    ],
                  ),
                ),
              ] else ...[
                if (_remoteLocations.isNotEmpty)
                  InteractiveMapPreview(
                    height: 220,
                    query: _remoteLocations.first['name']?.toString() ?? 'Services near you',
                    center: LatLng(
                      (_remoteLocations.first['lat'] as num?)?.toDouble() ?? 43.5890,
                      (_remoteLocations.first['lng'] as num?)?.toDouble() ?? -79.6441,
                    ),
                    mapPins: [
                      for (int i = 0; i < _remoteLocations.length && i < 12; i++)
                        if (_remoteLocations[i]['lat'] != null && _remoteLocations[i]['lng'] != null)
                          MapPinData(
                            label: '${i + 1}',
                            title: _remoteLocations[i]['name']?.toString() ?? '',
                            position: LatLng(
                              (_remoteLocations[i]['lat'] as num).toDouble(),
                              (_remoteLocations[i]['lng'] as num).toDouble(),
                            ),
                          ),
                    ],
                  ),
                const SizedBox(height: 14),
                Expanded(
                  child: _loadingRemote
                      ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                      : _remoteLocations.isEmpty
                          ? ListView(
                              children: [
                                FigmaNoticeBanner(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _remoteError
                                            ? "We couldn't load nearby offices. Check your connection and try again."
                                            : 'No verified nearby offices are published for this area yet. Check back soon or ask a settlement worker for help.',
                                        style: const TextStyle(
                                          fontFamily: AppTypography.fontBody,
                                          fontSize: 13,
                                          height: 1.45,
                                          color: AppColors.primary,
                                        ),
                                      ),
                                      if (_remoteError) ...[
                                        const SizedBox(height: 8),
                                        TextButton(
                                          onPressed: _loadNearby,
                                          style: TextButton.styleFrom(
                                            padding: EdgeInsets.zero,
                                            minimumSize: const Size(48, 40),
                                          ),
                                          child: const Text('Try again'),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            )
                          : ListView.separated(
                              itemCount: _remoteLocations.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 12),
                              itemBuilder: (context, idx) {
                                final loc = _remoteLocations[idx];
                                final km = loc['km'];
                                final address = (loc['address'] ?? '').toString();
                                final city = (loc['city'] ?? '').toString();
                                final sub = [
                                  if (km != null) '$km km',
                                  if (address.isNotEmpty) address else city,
                                  if ((loc['phone'] ?? '').toString().isNotEmpty)
                                    loc['phone'].toString(),
                                ].join(' · ');
                                return _buildLocationCard(
                                  context,
                                  num: '${idx + 1}',
                                  title: (loc['name'] ?? '').toString(),
                                  sub: sub,
                                  tag: (loc['coord_verified'] == true)
                                      ? 'Verified location'
                                      : 'Location approximate until verified',
                                  onDetailsTap: () => context.push('/location-detail'),
                                );
                              },
                            ),
                ),
              ],
              const SizedBox(height: 8),

              // Privacy Footnote
              Text.rich(
                TextSpan(
                  text:
                      'Using approximate location while the app is open. Not stored. ',
                  style: const TextStyle(
                    fontFamily: AppTypography.fontBody,
                    fontSize: 12,
                    color: AppColors.dark300,
                  ),
                  children: [
                    WidgetSpan(
                      alignment: PlaceholderAlignment.baseline,
                      baseline: TextBaseline.alphabetic,
                      child: GestureDetector(
                        onTap: () => context.push('/consent'),
                        child: const Text(
                          'Change',
                          style: TextStyle(
                            fontFamily: AppTypography.fontBody,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLocationCard(
    BuildContext context, {
    required String num,
    required String title,
    required String sub,
    String? tag,
    required VoidCallback onDetailsTap,
  }) {
    return FigmaSurfaceCard(
      radius: 16,
      padding: const EdgeInsets.all(16),
      onTap: onDetailsTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: const BoxDecoration(
                  color: AppColors.secondary,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    num,
                    style: const TextStyle(
                      fontFamily: AppTypography.fontBody,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontFamily: AppTypography.fontBody,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.mainFont,
                      ),
                    ),
                    const SizedBox(height: 3),
                    const Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: '2.1 km · '),
                          TextSpan(
                            text: 'Open now',
                            style: TextStyle(
                              color: AppColors.secondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          TextSpan(text: ' · closes [TIME]'),
                        ],
                      ),
                      style: TextStyle(
                        fontFamily: AppTypography.fontBody,
                        fontSize: 13,
                        color: AppColors.dark300,
                      ),
                    ),
                    if (tag != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        tag,
                        style: const TextStyle(
                          fontFamily: AppTypography.fontBody,
                          fontSize: 12.5,
                          color: AppColors.dark200,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                flex: 4,
                child: InkWell(
                  onTap: () => openInMaps(context, 'Service Canada'),
                  borderRadius: BorderRadius.circular(30),
                  child: Container(
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(30),
                    ),
                    alignment: Alignment.center,
                    child: const Text(
                      'Directions',
                      style: TextStyle(
                        fontFamily: AppTypography.fontBody,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 3,
                child: InkWell(
                  onTap: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Calling (905) 555-0199...'),
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(30),
                  child: Container(
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.dark50,
                      border: Border.all(color: AppColors.dark100),
                      borderRadius: BorderRadius.circular(30),
                    ),
                    alignment: Alignment.center,
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.phone_outlined,
                          size: 15,
                          color: AppColors.mainFont,
                        ),
                        SizedBox(width: 4),
                        Text(
                          'Call',
                          style: TextStyle(
                            fontFamily: AppTypography.fontBody,
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: AppColors.mainFont,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 3,
                child: InkWell(
                  onTap: onDetailsTap,
                  borderRadius: BorderRadius.circular(30),
                  child: Container(
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.dark50,
                      border: Border.all(color: AppColors.dark100),
                      borderRadius: BorderRadius.circular(30),
                    ),
                    alignment: Alignment.center,
                    child: const Text(
                      'Details',
                      style: TextStyle(
                        fontFamily: AppTypography.fontBody,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: AppColors.mainFont,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
