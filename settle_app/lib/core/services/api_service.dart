import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/app_env.dart';
import '../network/api_client.dart';

/// High-level calls to the Settle backend (auth, content, plan, account).
class SettleApiService {
  SettleApiService(this._client);
  final ApiClient _client;

  bool get enabled => AppEnv.backendEnabled;

  // ---- Auth ----
  Future<Map<String, dynamic>> requestOtp(String email, {String purpose = 'sign_in'}) async {
    final data = await _client.post('/auth/request-otp/', data: {'email': email, 'purpose': purpose});
    return Map<String, dynamic>.from(data as Map);
  }

  Future<Map<String, dynamic>> verifyOtp(String email, String code) async {
    final data = await _client.post('/auth/verify-otp/', data: {'email': email, 'code': code});
    return Map<String, dynamic>.from(data as Map);
  }

  Future<Map<String, dynamic>> fetchMe() async {
    final data = await _client.get('/me/');
    return Map<String, dynamic>.from(data as Map);
  }

  Future<Map<String, dynamic>> updateMe({String? firstName, String? lastName}) async {
    final data = await _client.patch('/me/', data: {
      if (firstName != null) 'first_name': firstName,
      if (lastName != null) 'last_name': lastName,
    });
    return Map<String, dynamic>.from(data as Map);
  }

  Future<void> logout() async {
    await _client.post('/auth/logout/');
  }

  Future<void> submitConsents(List<Map<String, dynamic>> consents) async {
    await _client.post('/consents/', data: {'consents': consents});
  }

  // ---- Content ----
  Future<List<dynamic>> fetchJourney(String provinceCode) async {
    final data = await _client.get('/journey/', query: {'province': provinceCode});
    return List<dynamic>.from(data as List);
  }

  Future<Map<String, dynamic>?> fetchTaskDetail(String key,
      {String province = 'ON', double? lat, double? lng}) async {
    final data = await _client.get('/tasks/${Uri.encodeComponent(key)}/', query: {
      'province': province,
      if (lat != null) 'lat': lat,
      if (lng != null) 'lng': lng,
    });
    if (data is Map) return Map<String, dynamic>.from(data);
    return null;
  }

  Future<Map<String, dynamic>> fetchExplore() async {
    final data = await _client.get('/explore/');
    return Map<String, dynamic>.from(data as Map);
  }

  Future<List<dynamic>> fetchNearby({double? lat, double? lng, String? category}) async {
    final data = await _client.get('/places/nearby/', query: {
      if (lat != null) 'lat': lat,
      if (lng != null) 'lng': lng,
      if (category != null && category.isNotEmpty) 'category': category,
    });
    return List<dynamic>.from(data as List);
  }

  Future<List<dynamic>> fetchPathways() async {
    final data = await _client.get('/public/pathways/');
    return List<dynamic>.from(data as List);
  }

  Future<Map<String, dynamic>?> fetchPathway(String key) async {
    final data = await _client.get('/public/pathways/${Uri.encodeComponent(key)}/');
    if (data is Map) return Map<String, dynamic>.from(data);
    return null;
  }

  Future<Map<String, dynamic>?> fetchGuide(String key) async {
    final data = await _client.get('/public/guides/${Uri.encodeComponent(key)}/');
    if (data is Map) return Map<String, dynamic>.from(data);
    return null;
  }

  Future<Map<String, dynamic>> search(String q, {String province = 'ON'}) async {
    final data = await _client.get('/search/', query: {'q': q, 'province': province});
    return Map<String, dynamic>.from(data as Map);
  }

  Future<void> reportTask(String key, String reason, String note) async {
    await _client.post('/tasks/${Uri.encodeComponent(key)}/report/', data: {'reason': reason, 'note': note});
  }

  // ---- Onboarding / plan ----
  Future<Map<String, dynamic>> completeOnboarding(Map<String, dynamic> payload) async {
    final data = await _client.post('/onboarding/household/', data: payload);
    return Map<String, dynamic>.from(data as Map);
  }

  Future<Map<String, dynamic>> fetchHousehold() async {
    final data = await _client.get('/household/');
    return Map<String, dynamic>.from(data as Map);
  }

  Future<Map<String, dynamic>> updateHousehold(Map<String, dynamic> payload) async {
    final data = await _client.patch('/household/', data: payload);
    return Map<String, dynamic>.from(data as Map);
  }

  Future<Map<String, dynamic>> addMember(Map<String, dynamic> member) async {
    final data = await _client.post('/household/members/', data: member);
    return Map<String, dynamic>.from(data as Map);
  }

  Future<void> removeMember(String memberId) async {
    await _client.delete('/household/members/$memberId/');
  }

  Future<Map<String, dynamic>> recalculate(String event, {Map<String, dynamic>? changes}) async {
    final data = await _client.post('/plan/recalculate/', data: {'event': event, ...?changes});
    return Map<String, dynamic>.from(data as Map);
  }

  Future<Map<String, dynamic>> fetchPlan() async {
    final data = await _client.get('/plan/');
    return Map<String, dynamic>.from(data as Map);
  }

  Future<Map<String, dynamic>?> updateTaskState(
    String taskKey, {
    required String state,
    String? memberId,
    String? memberName,
    String? snoozedUntil,
    String? doneAt,
  }) async {
    final data = await _client.post('/plan/tasks/${Uri.encodeComponent(taskKey)}/state/', data: {
      'state': state,
      if (memberId != null) 'member_id': memberId,
      if (memberName != null) 'member_name': memberName,
      if (snoozedUntil != null) 'snoozed_until': snoozedUntil,
      if (doneAt != null) 'done_at': doneAt,
    });
    if (data is Map) return Map<String, dynamic>.from(data);
    return null;
  }

  Future<void> tickChecklist(String itemId, {required bool ticked, String? memberName}) async {
    await _client.post('/plan/checklist/$itemId/tick/', data: {
      'ticked': ticked,
      if (memberName != null) 'member_name': memberName,
    });
  }

  Future<List<dynamic>> fetchReminders() async {
    final data = await _client.get('/plan/reminders/');
    return List<dynamic>.from(data as List);
  }

  Future<Map<String, dynamic>> createReminder({
    required String taskKey,
    required String fireAt,
    String? memberName,
    String channel = 'push',
  }) async {
    final data = await _client.post('/plan/reminders/', data: {
      'task_key': taskKey,
      'fire_at': fireAt,
      'channel': channel,
      if (memberName != null) 'member_name': memberName,
    });
    return Map<String, dynamic>.from(data as Map);
  }

  Future<void> deleteReminder(String reminderId) async {
    await _client.delete('/plan/reminders/$reminderId/');
  }

  Future<List<dynamic>> fetchSaved() async {
    final data = await _client.get('/plan/saved/');
    return List<dynamic>.from(data as List);
  }

  Future<Map<String, dynamic>> addSaved(String itemType, {String? key, String? itemId}) async {
    final data = await _client.post('/plan/saved/', data: {
      'item_type': itemType,
      if (key != null) 'key': key,
      if (itemId != null) 'item_id': itemId,
    });
    return Map<String, dynamic>.from(data as Map);
  }

  Future<void> removeSaved(String savedId) async {
    await _client.delete('/plan/saved/$savedId/');
  }

  // ---- Account ----
  Future<Map<String, dynamic>> exportAccount() async {
    final data = await _client.post('/account/export/');
    return Map<String, dynamic>.from(data as Map);
  }

  Future<List<int>> exportAccountPdf() async {
    return _client.getBytes('/account/export/pdf/');
  }

  Future<void> pauseAccount(bool paused) async {
    await _client.post('/account/pause/', data: {'paused': paused});
  }

  Future<Map<String, dynamic>> deleteAccount() async {
    final data = await _client.post('/account/delete/');
    return Map<String, dynamic>.from(data as Map);
  }
}

final settleApiProvider = Provider<SettleApiService>((ref) {
  return SettleApiService(ref.watch(apiClientProvider));
});
