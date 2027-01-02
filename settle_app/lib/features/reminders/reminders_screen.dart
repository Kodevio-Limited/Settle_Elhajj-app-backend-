import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/config/app_env.dart';
import '../../core/services/api_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/figma_onboarding_widgets.dart';

class RemindersScreen extends ConsumerStatefulWidget {
  const RemindersScreen({super.key});

  @override
  ConsumerState<RemindersScreen> createState() => _RemindersScreenState();
}

class _RemindersScreenState extends ConsumerState<RemindersScreen> {
  List<Map<String, dynamic>> _remote = const [];
  bool _loading = false;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    if (AppEnv.backendEnabled) Future.microtask(_load);
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = false;
    });
    try {
      final res = await ref.read(settleApiProvider).fetchReminders();
      if (!mounted) return;
      setState(() {
        _remote = res
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header preserving Back + 'Settings' pill
              FigmaSubPageHeader(
                title: 'Reminders',
                onBack: () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/home');
                  }
                },
                trailing: InkWell(
                  onTap: () => context.push('/reminders/settings'),
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    height: 40,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: AppColors.dark50,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    alignment: Alignment.center,
                    child: const Text(
                      'Settings',
                      style: TextStyle(
                        fontFamily: AppTypography.fontBody,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.mainFont,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Pill Segmented Tabs: Upcoming / Calendar
              FigmaSegmentedTabs(
                leftLabel: 'Upcoming',
                rightLabel: 'Calendar',
                isLeftSelected: true,
                onLeftTap: () {},
                onRightTap: () =>
                    context.pushReplacement('/reminders/calendar'),
              ),
              const SizedBox(height: 20),

              if (AppEnv.isDemoOrTest) ...[
                _buildSectionHeader('Today', AppColors.red),
                const SizedBox(height: 8),
                _buildReminderCard(
                  barColor: const Color(0xFFCA292E),
                  title: 'Gather documents for SIN',
                  subtitle: 'Layla, Omar · 1 of 3 ready',
                  onTap: () => context.push('/checklists'),
                ),
                const SizedBox(height: 18),
                _buildSectionHeader('Tomorrow', AppColors.dark300),
                const SizedBox(height: 8),
                _buildReminderCard(
                  barColor: AppColors.primary,
                  title: 'Visit Service Canada',
                  subtitle: 'Mississauga centre · 2.1 km · you planned this',
                  onTap: () => context.push('/task-actions/location-detail'),
                ),
                const SizedBox(height: 18),
                _buildSectionHeader('This week', AppColors.dark300),
                const SizedBox(height: 8),
                _buildReminderCard(
                  barColor: AppColors.primary,
                  title: 'Book school registration',
                  subtitle: 'Sami, Nour',
                  onTap: () => context.push('/family/member-child'),
                ),
                const SizedBox(height: 10),
                _buildReminderCard(
                  barColor: AppColors.primary,
                  title: 'Health cards at ServiceOntario',
                  subtitle: 'Everyone',
                  onTap: () => context.push('/checklists'),
                ),
                const SizedBox(height: 18),
                _buildSectionHeader('Later', AppColors.dark300),
                const SizedBox(height: 8),
                _buildReminderCard(
                  barColor: AppColors.dark200,
                  title: 'Your first Canadian tax return',
                  subtitle: "Spring 2027 · we'll remind you in time",
                  onTap: () => context.go('/journey'),
                ),
              ] else ...[
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                else if (_error)
                  FigmaNoticeBanner(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "We couldn't load your reminders. Check your connection and try again.",
                          style: AppTypography.body2.copyWith(color: AppColors.primary),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: _load,
                          style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(48, 40)),
                          child: const Text('Try again'),
                        ),
                      ],
                    ),
                  )
                else if (_remote.isEmpty)
                  FigmaNoticeBanner(
                    child: Text(
                      'No reminders yet. Tap "Remind me later" on a task to plan one.',
                      style: AppTypography.body2.copyWith(color: AppColors.primary),
                    ),
                  )
                else
                  ..._remote.map((r) {
                    final dt = DateTime.tryParse((r['fire_at'] ?? '').toString());
                    final when = dt == null
                        ? ''
                        : '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _buildReminderCard(
                        barColor: AppColors.primary,
                        title: (r['task_title'] ?? 'Reminder').toString(),
                        subtitle: '${(r['member_name'] ?? '').toString()} · $when',
                        onTap: () => context.push('/tasks/${Uri.encodeComponent((r['task_key'] ?? '').toString())}'),
                      ),
                    );
                  }),
              ],
              const SizedBox(height: 28),

              Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Quiet hours 9 pm – 8 am · ',
                      style: TextStyle(
                        fontFamily: AppTypography.fontBody,
                        fontSize: 13,
                        color: AppColors.dark300,
                      ),
                    ),
                    InkWell(
                      onTap: () => context.push('/reminders/settings'),
                      child: const Text(
                        'Change',
                        style: TextStyle(
                          fontFamily: AppTypography.fontBody,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primary,
                          decoration: TextDecoration.underline,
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

  Widget _buildSectionHeader(String title, Color color) {
    return Text(
      title.toUpperCase(),
      style: TextStyle(
        fontFamily: AppTypography.fontBody,
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.6,
        color: color,
      ),
    );
  }

  Widget _buildReminderCard({
    required Color barColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return FigmaSurfaceCard(
      radius: 14,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      onTap: onTap,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 3.5,
              decoration: BoxDecoration(
                color: barColor,
                borderRadius: BorderRadius.circular(2),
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
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.mainFont,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontFamily: AppTypography.fontBody,
                      fontSize: 13,
                      color: AppColors.dark200,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
