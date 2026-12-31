import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/config/app_env.dart';
import '../../../core/storage/local_store.dart';

/// Tracks which settlement stages (e.g. '1', '2', ...) are marked done.
class StageDoneNotifier extends StateNotifier<Set<String>> {
  StageDoneNotifier(this._store)
      : super(AppEnv.isDemoOrTest ? const {'1'} : const {}) {
    final raw = _store.getString(_key);
    if (raw != null && raw.isNotEmpty) {
      try {
        state = (jsonDecode(raw) as List).map((e) => e.toString()).toSet();
      } catch (_) {}
    }
  }

  static const _key = 'settle_stage_done_v1';
  final LocalStore _store;

  void _save() => _store.setString(_key, jsonEncode(state.toList()));

  void markDone(String stageId) {
    state = {...state, stageId};
    _save();
  }

  void unmarkDone(String stageId) {
    state = {...state}..remove(stageId);
    _save();
  }

  void clear() {
    state = const {};
    _save();
  }
}

final stageDoneProvider =
    StateNotifierProvider<StageDoneNotifier, Set<String>>(
  (ref) => StageDoneNotifier(ref.watch(localStoreProvider)),
);

/// Tracks completed task titles (lowercased) across Home, Stages, and Tasks.
class TaskDoneNotifier extends StateNotifier<Set<String>> {
  TaskDoneNotifier(this._store) : super(const {}) {
    final raw = _store.getString(_key);
    if (raw != null && raw.isNotEmpty) {
      try {
        state = (jsonDecode(raw) as List).map((e) => e.toString()).toSet();
      } catch (_) {}
    }
  }

  static const _key = 'settle_task_done_v1';
  final LocalStore _store;

  void _save() => _store.setString(_key, jsonEncode(state.toList()));

  void markDone(String title) {
    final key = title.trim().toLowerCase();
    if (key.isEmpty) return;
    state = {...state, key};
    _save();
  }

  void unmarkDone(String title) {
    final key = title.trim().toLowerCase();
    if (key.isEmpty) return;
    state = {...state}..remove(key);
    _save();
  }

  void replaceAll(Iterable<String> titles) {
    state = titles
        .map((t) => t.trim().toLowerCase())
        .where((t) => t.isNotEmpty)
        .toSet();
    _save();
  }

  void clear() {
    state = const {};
    _save();
  }

  bool isDone(String title) => state.contains(title.trim().toLowerCase());
}

final taskDoneProvider =
    StateNotifierProvider<TaskDoneNotifier, Set<String>>(
  (ref) => TaskDoneNotifier(ref.watch(localStoreProvider)),
);

/// Tracks which family members completed a task (lowercased title -> member set).
class TaskMemberDoneNotifier extends StateNotifier<Map<String, Set<String>>> {
  TaskMemberDoneNotifier(this._store) : super(const {}) {
    final raw = _store.getString(_key);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as Map;
        state = decoded.map((k, v) => MapEntry(
              k.toString(),
              (v as List).map((e) => e.toString()).toSet(),
            ));
      } catch (_) {}
    }
  }

  static const _key = 'settle_task_members_v1';
  final LocalStore _store;

  void _save() => _store.setString(
        _key,
        jsonEncode(state.map((k, v) => MapEntry(k, v.toList()))),
      );

  void markMembersDone(String title, Set<String> members) {
    final key = title.trim().toLowerCase();
    if (key.isEmpty || members.isEmpty) return;
    final prev = state[key] ?? const <String>{};
    state = {...state, key: {...prev, ...members}};
    _save();
  }

  void replaceAll(Map<String, Set<String>> map) {
    final next = <String, Set<String>>{};
    map.forEach((title, members) {
      final key = title.trim().toLowerCase();
      if (key.isNotEmpty && members.isNotEmpty) {
        next[key] = {...members};
      }
    });
    state = next;
    _save();
  }

  void clear() {
    state = const {};
    _save();
  }
}

final taskMemberDoneProvider =
    StateNotifierProvider<TaskMemberDoneNotifier, Map<String, Set<String>>>(
  (ref) => TaskMemberDoneNotifier(ref.watch(localStoreProvider)),
);

/// Tracks completion date label (e.g. 'Sep 29') per task title (lowercased).
class TaskCompletionDateNotifier extends StateNotifier<Map<String, DateTime>> {
  TaskCompletionDateNotifier(this._store) : super(const {}) {
    final raw = _store.getString(_key);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as Map;
        state = decoded.map((k, v) => MapEntry(
              k.toString(),
              DateTime.parse(v.toString()),
            ));
      } catch (_) {}
    }
  }

  static const _key = 'settle_task_dates_v1';
  final LocalStore _store;

  void _save() => _store.setString(
        _key,
        jsonEncode(state.map((k, v) => MapEntry(k, v.toIso8601String()))),
      );

  void setDate(String title, DateTime date) {
    final key = title.trim().toLowerCase();
    if (key.isEmpty) return;
    state = {...state, key: DateTime(date.year, date.month, date.day)};
    _save();
  }

  void clear() {
    state = const {};
    _save();
  }
}

final taskCompletionDateProvider =
    StateNotifierProvider<TaskCompletionDateNotifier, Map<String, DateTime>>(
  (ref) => TaskCompletionDateNotifier(ref.watch(localStoreProvider)),
);

/// Remembers the Stage ID and exact StageTask title that opened a task flow.
final lastOpenedStageIdProvider = StateProvider<String?>((ref) => null);
final lastOpenedTaskTitleProvider = StateProvider<String?>((ref) => null);

/// Latest personal plan payload from the backend (summary, members, today).
final planSummaryProvider = StateProvider<Map<String, dynamic>?>((ref) => null);

/// Maps app task IDs / titles to backend task keys (e.g. TaskSIN -> sin).
final taskKeyResolverProvider = StateProvider<Map<String, String>>((ref) => const {});
