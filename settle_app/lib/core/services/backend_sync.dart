import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/app_env.dart';
import '../network/api_client.dart';
import '../storage/local_store.dart';
import '../../features/auth/auth_provider.dart';
import '../../features/journey/providers/journey_progress_provider.dart';
import '../../features/onboarding/onboarding_provider.dart';
import '../../features/stages/models/stage_data.dart';
import '../../features/stages/providers/stages_provider.dart';
import 'api_service.dart';
import 'content_status.dart';

/// Latest explore payload from the backend (places / events / passes / offers).
final exploreRemoteProvider = StateProvider<Map<String, dynamic>?>((ref) => null);

/// Latest public pathways from the backend.
final pathwaysRemoteProvider = StateProvider<List<dynamic>?>((ref) => null);

String provinceCodeFromName(String name) {
  final raw = name.trim().toLowerCase();
  const map = {
    'ontario': 'ON', 'on': 'ON',
    'british columbia': 'BC', 'bc': 'BC',
    'alberta': 'AB', 'ab': 'AB',
    'quebec': 'QC', 'québec': 'QC', 'qc': 'QC',
    'manitoba': 'MB', 'mb': 'MB',
    'saskatchewan': 'SK', 'sk': 'SK',
    'nova scotia': 'NS', 'ns': 'NS',
    'new brunswick': 'NB', 'nb': 'NB',
    'newfoundland and labrador': 'NL', 'nl': 'NL',
    'prince edward island': 'PE', 'pe': 'PE',
    'yukon': 'YT', 'yt': 'YT',
    'northwest territories': 'NT', 'nt': 'NT',
    'nunavut': 'NU', 'nu': 'NU',
  };
  return map[raw] ?? (raw.length >= 2 ? raw.substring(0, 2).toUpperCase() : 'ON');
}

class BackendSync {
  BackendSync(this._ref);
  final Ref _ref;
  bool _busy = false;

  static const _pendingTasksKey = 'settle_pending_task_updates_v1';
  static const _pendingOnboardingKey = 'settle_pending_onboarding_v1';

  SettleApiService get _api => _ref.read(settleApiProvider);
  AuthNotifier get _auth => _ref.read(authProvider.notifier);
  OnboardingNotifier get _onboarding => _ref.read(onboardingProvider.notifier);
  LocalStore get _store => _ref.read(localStoreProvider);

  String get _provinceCode =>
      provinceCodeFromName(_ref.read(onboardingProvider).province);

  Future<void> bootstrap() async {
    if (!AppEnv.backendEnabled || _busy) return;
    _busy = true;
    try {
      await _flushPendingOnboarding();
      final auth = _ref.read(authProvider);
      if (auth.token != null) {
        try {
          final me = await _api.fetchMe();
          final user = me['user'];
          if (user is Map) {
            _auth.applySignedInUser(
              token: auth.token!,
              user: Map<String, dynamic>.from(user),
            );
          }
          final household = me['household'];
          if (household is Map) {
            _onboarding.applyHouseholdFromServer(
              Map<String, dynamic>.from(household),
            );
          }
        } catch (_) {}
      }
      await refreshContent();
      if (_ref.read(authProvider).token != null) {
        await flushPending();
        await refreshPlan();
      }
      await _refreshPublicExtras();
    } finally {
      _busy = false;
    }
  }

  Future<void> _refreshPublicExtras() async {
    // Explore (cache for offline)
    try {
      final explore = await _api.fetchExplore();
      _ref.read(exploreRemoteProvider.notifier).state = explore;
      await _store.setString('settle_cache_explore_v1', jsonEncode(explore));
    } catch (_) {
      final cached = _readCache('settle_cache_explore_v1');
      if (cached is Map) {
        _ref.read(exploreRemoteProvider.notifier).state = Map<String, dynamic>.from(cached);
      }
    }
    // Pathways (cache for offline)
    try {
      final pathways = await _api.fetchPathways();
      _ref.read(pathwaysRemoteProvider.notifier).state = pathways;
      await _store.setString('settle_cache_pathways_v1', jsonEncode(pathways));
    } catch (_) {
      final cached = _readCache('settle_cache_pathways_v1');
      if (cached is List) {
        _ref.read(pathwaysRemoteProvider.notifier).state = cached;
      }
    }
  }

  dynamic _readCache(String key) {
    final raw = _store.getString(key);
    if (raw == null || raw.isEmpty) return null;
    try {
      return jsonDecode(raw);
    } catch (_) {
      return null;
    }
  }

  /// Retry after an error/offline state (wired to every error-state button).
  Future<void> retry() async {
    if (!AppEnv.backendEnabled) return;
    _ref.read(contentStatusProvider.notifier).state = AppContentStatus.loading;
    _ref.read(contentStatusMessageProvider.notifier).state = null;
    _busy = false;
    await bootstrap();
  }

  /// Called right after OTP verification. Returns true if the user already has a household.
  Future<bool> onSignedIn() async {
    if (!AppEnv.backendEnabled) return false;
    bool hasHousehold = false;
    try {
      final me = await _api.fetchMe();
      final user = me['user'];
      final token = _ref.read(authProvider).token;
      if (token != null && user is Map) {
        _auth.applySignedInUser(
          token: token,
          user: Map<String, dynamic>.from(user),
        );
      }
      final household = me['household'];
      if (household is Map && household.isNotEmpty) {
        hasHousehold = true;
        _onboarding.applyHouseholdFromServer(
          Map<String, dynamic>.from(household),
        );
      }
    } catch (_) {}
    await refreshContent();
    if (hasHousehold) await refreshPlan();
    await flushPending();
    return hasHousehold;
  }

  Future<void> refreshContent() async {
    if (!AppEnv.backendEnabled) return;
    final hadContent = _ref.read(stagesProvider).isNotEmpty;
    if (!hadContent) {
      _ref.read(contentStatusProvider.notifier).state = AppContentStatus.loading;
    }
    final cacheKey = 'settle_cache_journey_${_provinceCode}_v1';
    try {
      final data = await _api.fetchJourney(_provinceCode);
      if (data.isNotEmpty) {
        _applyJourney(data);
        await _store.setString(cacheKey, jsonEncode(data));
      }
      _ref.read(contentStatusProvider.notifier).state = AppContentStatus.ready;
      _ref.read(contentStatusMessageProvider.notifier).state = null;
    } catch (e) {
      final cached = _readCache(cacheKey);
      if (cached is List && cached.isNotEmpty) {
        _applyJourney(cached);
        _ref.read(contentStatusProvider.notifier).state = AppContentStatus.offline;
        _ref.read(contentStatusMessageProvider.notifier).state =
            "You're offline. Showing saved content.";
      } else if (!hadContent) {
        _ref.read(contentStatusProvider.notifier).state = AppContentStatus.error;
        _ref.read(contentStatusMessageProvider.notifier).state = e is ApiException
            ? e.message
            : "We couldn't reach Settle. Check your connection and try again.";
      }
    }
  }

  Future<void> refreshPlan() async {
    if (!AppEnv.backendEnabled || _ref.read(authProvider).token == null) return;
    try {
      final plan = await _api.fetchPlan();
      if (plan['stages'] is List) {
        _applyPlan(plan);
      }
    } catch (_) {}
  }

  Future<void> completeOnboarding({bool pruneMembers = false}) async {
    if (!AppEnv.backendEnabled) return;
    final payload = _ref.read(onboardingProvider).toApiPayload();
    if (pruneMembers) payload['prune_members'] = true;
    await _sendOnboarding(payload);
  }

  Future<void> _sendOnboarding(Map<String, dynamic> payload) async {
    try {
      final res = await _api.completeOnboarding(payload);
      final token = res['token']?.toString();
      if (token != null &&
          token.isNotEmpty &&
          _ref.read(authProvider).token == null) {
        _auth.applySignedInUser(token: token, user: const {});
      }
      final household = res['household'];
      if (household is Map) {
        _onboarding.applyHouseholdFromServer(
          Map<String, dynamic>.from(household),
        );
      }
      final plan = res['plan'];
      if (plan is Map) {
        _applyPlan(Map<String, dynamic>.from(plan));
      }
      await _store.remove(_pendingOnboardingKey);
      await refreshContent();
      await flushPending();
    } on ApiException {
      await _store.setString(_pendingOnboardingKey, jsonEncode(payload));
    } catch (_) {
      await _store.setString(_pendingOnboardingKey, jsonEncode(payload));
    }
  }

  Future<void> _flushPendingOnboarding() async {
    final raw = _store.getString(_pendingOnboardingKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final payload = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      await _sendOnboarding(payload);
    } catch (_) {}
  }

  void _applyJourney(List<dynamic> data) {
    final stageModels = _mapJourneyToStages(data);
    _ref.read(stagesProvider.notifier).replace(stageModels);
    final resolver = <String, String>{};
    for (final stage in data.whereType<Map>()) {
      for (final task in ((stage['tasks'] as List?) ?? const []).whereType<Map>()) {
        _addResolver(resolver, task);
      }
    }
    _ref.read(taskKeyResolverProvider.notifier).state = resolver;
  }

  void _applyPlan(Map<String, dynamic> plan) {
    _ref.read(planSummaryProvider.notifier).state = {
      'summary': plan['summary'],
      'members': plan['members'],
      'today': plan['today'],
      'household': plan['household'],
    };

    final doneTitles = <String>[];
    final memberDone = <String, Set<String>>{};
    final dates = <String, DateTime>{};
    final resolver = <String, String>{'__from_plan': '1'};
    final stages = <StageModel>[];
    int ordinal = 0;

    final rawStages = (plan['stages'] as List?) ?? const [];
    for (final rawStage in rawStages.whereType<Map>()) {
      final stage = Map<String, dynamic>.from(rawStage);
      final tasksRaw = (stage['tasks'] as List?) ?? const [];
      final stageKey = (stage['key'] ?? '').toString();
      final stream = (stage['stream'] ?? 'settling').toString();
      if (stream != 'pre_arrival' && stream != 'university') ordinal++;
      final stageId = _stageIdFor(stageKey, ordinal);
      final stageTasks = <StageTask>[];
      int idx = 0;
      for (final rawTask in tasksRaw.whereType<Map>()) {
        idx++;
        final task = Map<String, dynamic>.from(rawTask);
        final key = (task['key'] ?? '').toString();
        final title = (task['title'] ?? '').toString();
        final design = (task['design_screen'] ?? '').toString();
        final members = ((task['members'] as List?) ?? const []).whereType<Map>().toList();
        final hasMembers = members.isNotEmpty;
        final allLocked = hasMembers && members.every((m) => m['locked'] == true);
        final isDone = task['done'] == true;
        final memberNamesForTask = <String>{};
        for (final m in members) {
          if (m['state'] == 'done') {
            final name = (m['member_name'] ?? '').toString();
            if (name.isNotEmpty) memberNamesForTask.add(name);
            final doneAt = m['done_at']?.toString();
            if (doneAt != null && doneAt.isNotEmpty && !dates.containsKey(title.toLowerCase())) {
              final parsed = DateTime.tryParse(doneAt);
              if (parsed != null) dates[title.toLowerCase()] = parsed;
            }
          }
        }
        if (memberNamesForTask.isNotEmpty) {
          memberDone[title] = memberNamesForTask;
        }
        if (isDone && title.isNotEmpty) doneTitles.add(title);
        _addResolver(resolver, task);
        final summary = (task['summary'] ?? '').toString();
        final state = (task['state'] ?? '').toString();
        String sub;
        if (isDone) {
          sub = 'Done';
        } else if (allLocked) {
          sub = (members.first['locked_reason'] ?? 'Locked').toString();
        } else if (state == 'not_for_me') {
          sub = 'Not for me';
        } else {
          sub = summary.isNotEmpty ? summary : (key.isNotEmpty ? key : title);
        }
        stageTasks.add(StageTask(
          id: design.isNotEmpty ? design : key,
          title: title,
          badge: idx.toString(),
          sub: sub,
          isDone: isDone,
          isLocked: allLocked,
          href: '',
        ));
      }
      final allDone = stageTasks.isNotEmpty && stageTasks.every((t) => t.isDone);
      stages.add(StageModel(
        id: stageId,
        key: stageKey,
        title: (stage['title'] ?? '').toString(),
        tag: _stageTag(stageKey, stream, ordinal, allDone),
        desc: (stage['description'] ?? '').toString(),
        tasks: stageTasks,
      ));
    }
    if (stages.isNotEmpty) {
      _ref.read(stagesProvider.notifier).replace(stages);
    }
    _ref.read(taskKeyResolverProvider.notifier).state = resolver;
    _ref.read(taskDoneProvider.notifier).replaceAll(doneTitles);
    _ref.read(taskMemberDoneProvider.notifier).replaceAll(memberDone);
    final dateNotifier = _ref.read(taskCompletionDateProvider.notifier);
    dates.forEach((title, date) => dateNotifier.setDate(title, date));
    final summary = plan['summary'];
    if (summary is Map && summary['percent'] != null) {
      // Home progress is derived from planSummaryProvider.
    }
  }

  void _addResolver(Map<String, String> resolver, Map task) {
    final key = (task['key'] ?? '').toString();
    if (key.isEmpty) return;
    final design = (task['design_screen'] ?? '').toString();
    final title = (task['title'] ?? '').toString();
    if (design.isNotEmpty) {
      resolver[design] = key;
      resolver[design.toLowerCase()] = key;
    }
    resolver[key] = key;
    resolver[key.toLowerCase()] = key;
    if (title.isNotEmpty) {
      resolver[title] = key;
      resolver[title.toLowerCase()] = key;
    }
  }

  List<StageModel> _mapJourneyToStages(List<dynamic> data) {
    final stages = <StageModel>[];
    final done = _ref.read(taskDoneProvider);
    int ordinal = 0;
    for (final rawStage in data.whereType<Map>()) {
      final stage = Map<String, dynamic>.from(rawStage);
      final stageKey = (stage['key'] ?? '').toString();
      final stream = (stage['stream'] ?? 'settling').toString();
      if (stream != 'pre_arrival' && stream != 'university') ordinal++;
      final stageId = _stageIdFor(stageKey, ordinal);
      final tasksRaw = (stage['tasks'] as List?) ?? const [];
      final stageTasks = <StageTask>[];
      int idx = 0;
      for (final rawTask in tasksRaw.whereType<Map>()) {
        idx++;
        final task = Map<String, dynamic>.from(rawTask);
        final key = (task['key'] ?? '').toString();
        final title = (task['title'] ?? '').toString();
        final design = (task['design_screen'] ?? '').toString();
        final isDone = done.contains(title.trim().toLowerCase());
        final summary = (task['summary'] ?? '').toString();
        stageTasks.add(StageTask(
          id: design.isNotEmpty ? design : key,
          title: title,
          badge: idx.toString(),
          sub: summary.isNotEmpty ? summary : (key.isNotEmpty ? key : title),
          isDone: isDone,
          isLocked: false,
          href: '',
        ));
      }
      final allDone = stageTasks.isNotEmpty && stageTasks.every((t) => t.isDone);
      stages.add(StageModel(
        id: stageId,
        key: stageKey,
        title: (stage['title'] ?? '').toString(),
        tag: _stageTag(stageKey, stream, ordinal, allDone),
        desc: (stage['description'] ?? '').toString(),
        tasks: stageTasks,
      ));
    }
    return stages;
  }

  String _stageIdFor(String key, int ordinal) {
    const map = {
      'status': '1',
      'paperwork': '2',
      'housing': '3',
      'schools': '4',
      'university': '4b',
      'car': '5',
      'insurance': '6',
      'health': '7',
      'money': '8',
      'work': '9',
      'community': '10',
      'before-you-move': '11',
      'while-you-wait': '12',
    };
    return map[key] ?? ordinal.toString();
  }

  String _stageTag(String key, String stream, int ordinal, bool done) {
    if (stream == 'university') {
      return done ? 'Stage 4 · University stream · Done' : 'Stage 4 · University stream';
    }
    if (key == 'before-you-move') return 'Before you move';
    if (key == 'while-you-wait') return 'While you wait';
    final suffix = done ? ' · Done' : '';
    return 'Stage $ordinal of 10$suffix';
  }

  String? resolveTaskKey(String idOrTitle) {
    final map = _ref.read(taskKeyResolverProvider);
    final raw = idOrTitle.trim();
    final lower = raw.toLowerCase();
    return map[raw] ?? map[lower];
  }

  /// Sync a task state (done/snoozed/not_for_me/todo) to the backend.
  Future<void> syncTaskState({
    required String title,
    String? taskId,
    required String state,
    Set<String>? members,
    DateTime? date,
    String? snoozedUntil,
  }) async {
    if (!AppEnv.backendEnabled) return;
    final key = resolveTaskKey(taskId ?? title) ?? resolveTaskKey(title);
    final payload = {
      'title': title.trim(),
      'task_key': key,
      'state': state,
      if (members != null) 'members': members.toList(),
      if (date != null) 'done_at': date.toIso8601String(),
      if (snoozedUntil != null) 'snoozed_until': snoozedUntil,
    };
    if (_ref.read(authProvider).token == null) {
      await _queueTask(payload);
      return;
    }
    await _sendTaskState(payload, queueOnFailure: true);
  }

  Future<bool> _sendTaskState(Map<String, dynamic> payload,
      {bool queueOnFailure = false}) async {
    final key = resolveTaskKey(
      (payload['task_key'] ?? payload['title'] ?? '').toString(),
    );
    if (key == null) {
      if (queueOnFailure) await _queueTask(payload);
      return false;
    }
    final members = (payload['members'] as List?)?.map((e) => e.toString()).toList();
    final state = (payload['state'] ?? 'todo').toString();
    try {
      Map<String, dynamic>? lastPlan;
      if (members == null || members.isEmpty) {
        lastPlan = await _api.updateTaskState(
          key,
          state: state,
          doneAt: payload['done_at']?.toString(),
          snoozedUntil: payload['snoozed_until']?.toString(),
        );
      } else {
        for (final name in members) {
          lastPlan = await _api.updateTaskState(
            key,
            state: state,
            memberName: name,
            doneAt: payload['done_at']?.toString(),
            snoozedUntil: payload['snoozed_until']?.toString(),
          );
        }
      }
      final plan = lastPlan?['plan'];
      if (plan is Map) _applyPlan(Map<String, dynamic>.from(plan));
      return true;
    } catch (_) {
      if (queueOnFailure) await _queueTask(payload);
      return false;
    }
  }

  Future<void> _queueTask(Map<String, dynamic> payload) async {
    final list = _readPendingTasks();
    final exists = list.any((e) =>
        e['title'] == payload['title'] &&
        e['state'] == payload['state'] &&
        jsonEncode(e['members']) == jsonEncode(payload['members']));
    if (!exists) list.add(payload);
    await _store.setString(_pendingTasksKey, jsonEncode(list));
  }

  List<Map<String, dynamic>> _readPendingTasks() {
    final raw = _store.getString(_pendingTasksKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      return ((jsonDecode(raw) as List))
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> flushPending() async {
    if (!AppEnv.backendEnabled || _ref.read(authProvider).token == null) return;
    final pending = _readPendingTasks();
    if (pending.isEmpty) return;
    final remaining = <Map<String, dynamic>>[];
    for (final payload in pending) {
      final ok = await _sendTaskState(payload);
      if (!ok) remaining.add(payload);
    }
    await _store.setString(_pendingTasksKey, jsonEncode(remaining));
  }

  Future<void> syncChecklistTick(String itemId,
      {required bool ticked, String? memberName}) async {
    if (!AppEnv.backendEnabled || _ref.read(authProvider).token == null) return;
    try {
      await _api.tickChecklist(itemId, ticked: ticked, memberName: memberName);
    } catch (_) {}
  }

  Future<void> syncReminder({
    required String title,
    String? taskId,
    required DateTime date,
    String? memberName,
  }) async {
    if (!AppEnv.backendEnabled || _ref.read(authProvider).token == null) return;
    final key = resolveTaskKey(taskId ?? title) ?? resolveTaskKey(title);
    if (key == null) return;
    try {
      await _api.createReminder(
        taskKey: key,
        fireAt: date.toIso8601String(),
        memberName: memberName,
      );
    } catch (_) {}
  }

  Future<void> syncSavedAdd(String id, {required String itemType, String? key}) async {
    if (!AppEnv.backendEnabled || _ref.read(authProvider).token == null) return;
    try {
      final res = await _api.addSaved(itemType, key: key ?? id);
      final savedId = res['saved_id']?.toString() ?? res['id']?.toString();
      if (savedId != null) {
        final prefsRaw = _store.getString('settle_saved_map_v1');
        final map = <String, String>{};
        if (prefsRaw != null && prefsRaw.isNotEmpty) {
          try {
            (jsonDecode(prefsRaw) as Map).forEach((k, v) => map[k.toString()] = v.toString());
          } catch (_) {}
        }
        map[id] = savedId;
        await _store.setString('settle_saved_map_v1', jsonEncode(map));
      }
    } catch (_) {}
  }

  Future<void> syncSavedRemove(String id) async {
    if (!AppEnv.backendEnabled || _ref.read(authProvider).token == null) return;
    final prefsRaw = _store.getString('settle_saved_map_v1');
    if (prefsRaw == null || prefsRaw.isEmpty) return;
    try {
      final map = Map<String, dynamic>.from(jsonDecode(prefsRaw) as Map);
      final savedId = map[id]?.toString();
      if (savedId == null || savedId.isEmpty) return;
      await _api.removeSaved(savedId);
      map.remove(id);
      await _store.setString('settle_saved_map_v1', jsonEncode(map));
    } catch (_) {}
  }

  Future<bool> reportOutdated(String title, String reason, String note) async {
    if (!AppEnv.backendEnabled) return true;
    final key = resolveTaskKey(title) ?? resolveTaskKey(title);
    if (key == null) return false;
    try {
      await _api.reportTask(key, reason, note);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> sendReminderForTask({
    required String title,
    String? taskId,
    required DateTime date,
    String? memberName,
  }) async {
    if (!AppEnv.backendEnabled) return true;
    final key = resolveTaskKey(taskId ?? title) ?? resolveTaskKey(title);
    if (key == null) return false;
    try {
      await _api.createReminder(
        taskKey: key,
        fireAt: date.toIso8601String(),
        memberName: memberName,
      );
      return true;
    } catch (_) {
      return false;
    }
  }
}

final backendSyncProvider = Provider<BackendSync>((ref) => BackendSync(ref));
