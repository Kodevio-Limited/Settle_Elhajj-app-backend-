import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/config/app_env.dart';
import '../../core/network/api_client.dart';
import '../../core/services/api_service.dart';
import '../../core/storage/local_store.dart';

enum AuthStatus {
  unauthenticated,
  guest,
  authenticated,
}

class AuthState {
  final AuthStatus status;
  final String? email;
  final String? token;
  final String? userId;
  final String? firstName;
  final bool hasGivenConsent;
  final bool notificationsEnabled;
  final bool locationEnabled;
  final String? postalPrefix;
  final String? devOtpCode;
  final bool paused;
  final bool signUpFlow;

  const AuthState({
    this.status = AuthStatus.unauthenticated,
    this.email,
    this.token,
    this.userId,
    this.firstName,
    this.hasGivenConsent = false,
    this.notificationsEnabled = false,
    this.locationEnabled = false,
    this.postalPrefix,
    this.devOtpCode,
    this.paused = false,
    this.signUpFlow = false,
  });

  AuthState copyWith({
    AuthStatus? status,
    String? email,
    String? token,
    String? userId,
    String? firstName,
    bool? hasGivenConsent,
    bool? notificationsEnabled,
    bool? locationEnabled,
    String? postalPrefix,
    String? devOtpCode,
    bool clearDevCode = false,
    bool? paused,
    bool? signUpFlow,
  }) {
    return AuthState(
      status: status ?? this.status,
      email: email ?? this.email,
      token: token ?? this.token,
      userId: userId ?? this.userId,
      firstName: firstName ?? this.firstName,
      hasGivenConsent: hasGivenConsent ?? this.hasGivenConsent,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      locationEnabled: locationEnabled ?? this.locationEnabled,
      postalPrefix: postalPrefix ?? this.postalPrefix,
      devOtpCode: clearDevCode ? null : (devOtpCode ?? this.devOtpCode),
      paused: paused ?? this.paused,
      signUpFlow: signUpFlow ?? this.signUpFlow,
    );
  }
}

class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier(this._store, this._api, this._client)
      : super(const AuthState()) {
    _restore();
  }

  static const _kToken = 'settle_auth_token';
  static const _kEmail = 'settle_auth_email';
  static const _kStatus = 'settle_auth_status';
  static const _kConsent = 'settle_auth_consent';
  static const _kNotif = 'settle_auth_notif';
  static const _kLocation = 'settle_auth_location';
  static const _kPostal = 'settle_auth_postal';
  static const _kFirstName = 'settle_auth_first_name';
  static const _kUserId = 'settle_auth_user_id';

  final LocalStore _store;
  final SettleApiService _api;
  final ApiClient _client;

  void _restore() {
    final token = _store.getString(_kToken);
    final email = _store.getString(_kEmail);
    final statusRaw = _store.getString(_kStatus);
    final firstName = _store.getString(_kFirstName);
    final userId = _store.getString(_kUserId);
    if (token != null && token.isNotEmpty) {
      _client.token = token;
      state = AuthState(
        status: AuthStatus.authenticated,
        email: email,
        token: token,
        userId: userId,
        firstName: firstName,
        hasGivenConsent: _store.getBool(_kConsent) ?? false,
        notificationsEnabled: _store.getBool(_kNotif) ?? false,
        locationEnabled: _store.getBool(_kLocation) ?? false,
        postalPrefix: _store.getString(_kPostal),
      );
    } else if (statusRaw == 'guest') {
      state = const AuthState(status: AuthStatus.guest);
    }
  }

  void _persist() {
    if (state.token != null) {
      _store.setString(_kToken, state.token!);
    } else {
      _store.remove(_kToken);
    }
    if (state.email != null) _store.setString(_kEmail, state.email!);
    _store.setString(_kStatus, state.status.name);
    _store.setBool(_kConsent, state.hasGivenConsent);
    _store.setBool(_kNotif, state.notificationsEnabled);
    _store.setBool(_kLocation, state.locationEnabled);
    if (state.postalPrefix != null) _store.setString(_kPostal, state.postalPrefix!);
    if (state.firstName != null) _store.setString(_kFirstName, state.firstName!);
    if (state.userId != null) _store.setString(_kUserId, state.userId!);
  }

  void setGuest() {
    state = state.copyWith(status: AuthStatus.guest);
    _persist();
  }

  void setEmail(String email) {
    state = state.copyWith(email: email);
    _persist();
  }

  void verifyAndSignIn() {
    state = state.copyWith(status: AuthStatus.authenticated);
    _persist();
  }

  void applySignedInUser({
    required String token,
    Map<String, dynamic>? user,
  }) {
    _client.token = token;
    state = state.copyWith(
      status: AuthStatus.authenticated,
      token: token,
      email: user?['email']?.toString() ?? state.email,
      userId: user?['id']?.toString(),
      firstName: (user?['first_name']?.toString().isNotEmpty ?? false)
          ? user!['first_name'].toString()
          : state.firstName,
      clearDevCode: true,
    );
    _persist();
  }

  /// Sends a 6-digit email code. Returns an error message, or null on success.
  Future<String?> requestOtp(String email, {bool signUp = false}) async {
    if (!_api.enabled) {
      state = state.copyWith(email: email, signUpFlow: signUp);
      _persist();
      return null;
    }
    try {
      final res = await _api.requestOtp(email, purpose: signUp ? 'sign_up' : 'sign_in');
      final devCode = res['dev_code']?.toString();
      state = state.copyWith(
        email: email,
        devOtpCode: devCode,
        clearDevCode: devCode == null,
        signUpFlow: signUp,
      );
      _persist();
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (_) {
      return 'Something went wrong. Please try again.';
    }
  }

  /// Verifies the 6-digit code. Returns an error message, or null on success.
  Future<String?> verifyOtp(String email, String code) async {
    if (!AppEnv.backendEnabled) {
      verifyAndSignIn();
      return null;
    }
    try {
      final res = await _api.verifyOtp(email, code);
      final token = res['token']?.toString();
      if (token == null || token.isEmpty) {
        return 'That code could not be verified. Request a new one.';
      }
      final user = res['user'] is Map
          ? Map<String, dynamic>.from(res['user'] as Map)
          : <String, dynamic>{};
      applySignedInUser(token: token, user: user);
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (_) {
      return 'Something went wrong. Please try again.';
    }
  }

  void setConsent(bool consent) {
    state = state.copyWith(hasGivenConsent: consent);
    _persist();
  }

  void setNotifications(bool enabled) {
    state = state.copyWith(notificationsEnabled: enabled);
    _persist();
  }

  void setLocation(bool enabled, [String? postal]) {
    state = state.copyWith(locationEnabled: enabled, postalPrefix: postal);
    _persist();
  }

  void setPaused(bool paused) {
    state = state.copyWith(paused: paused);
    _persist();
  }

  Future<void> submitConsents({
    bool email = true,
    bool answers = true,
    bool reminders = true,
    bool location = true,
    bool analytics = false,
  }) async {
    setConsent(true);
    setNotifications(reminders);
    setLocation(location, state.postalPrefix);
    if (!_api.enabled || state.token == null) return;
    try {
      await _api.submitConsents([
        {'kind': 'terms', 'granted': true},
        {'kind': 'email', 'granted': email},
        {'kind': 'profile', 'granted': answers},
        {'kind': 'push', 'granted': reminders},
        {'kind': 'location', 'granted': location},
        {'kind': 'analytics', 'granted': analytics},
      ]);
    } catch (_) {
      // Consent local copy is still saved; retry happens on next launch.
    }
  }

  Future<bool> updateProfileName(String fullName) async {
    final name = fullName.trim();
    if (name.isEmpty) return false;
    state = state.copyWith(firstName: name);
    _persist();
    if (!_api.enabled || state.token == null) return true;
    try {
      final parts = name.split(RegExp(r'\s+'));
      final first = parts.first;
      final last = parts.length > 1 ? parts.sublist(1).join(' ') : '';
      await _api.updateMe(firstName: first, lastName: last);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> logout() async {
    if (_api.enabled && state.token != null) {
      try {
        await _api.logout();
      } catch (_) {}
    }
    signOut();
  }

  void signOut() {
    _client.token = null;
    state = const AuthState();
    _persist();
  }
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  return AuthNotifier(
    ref.watch(localStoreProvider),
    ref.watch(settleApiProvider),
    ref.watch(apiClientProvider),
  );
});
