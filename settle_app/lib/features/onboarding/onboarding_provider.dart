import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/config/app_env.dart';
import '../../core/models/user_profile.dart';
import '../../core/storage/local_store.dart';

class OnboardingState {
  final MoveStage moveStage;
  final String province;
  final String city;
  final String arrivalMonth;
  final bool everyoneArrivedTogether;
  final String? immigrationStatus;
  final List<HouseholdMember> members;
  final Set<String> priorities;
  final bool showThreeAtATime;

  const OnboardingState({
    this.moveStage = MoveStage.arrivedUnder3Months,
    this.province = 'Ontario',
    this.city = 'Mississauga',
    this.arrivalMonth = 'September',
    this.everyoneArrivedTogether = true,
    this.immigrationStatus = 'Permanent resident',
    this.members = const [
      HouseholdMember(
        id: 'self',
        name: 'Layla',
        relationship: 'self',
        age: 34,
      ),
      HouseholdMember(
        id: 'partner',
        name: 'Omar',
        relationship: 'partner',
        age: 36,
        profession: 'Civil engineer',
      ),
      HouseholdMember(
        id: 'student',
        name: 'Yasmin',
        relationship: 'adultChild',
        age: 20,
        isStudent: true,
      ),
      HouseholdMember(
        id: 'child1',
        name: 'Sami',
        relationship: 'child',
        age: 7,
      ),
      HouseholdMember(
        id: 'child2',
        name: 'Nour',
        relationship: 'child',
        age: 13,
      ),
    ],
    this.priorities = const {
      'Paperwork & IDs',
      'Finding a home',
      "Kids' school",
    },
    this.showThreeAtATime = true,
  });

  /// Demo persona used by DEMO builds and widget tests.
  factory OnboardingState.demo() => const OnboardingState();

  /// Clean starting state for a real signup — no demo persona.
  factory OnboardingState.real() => const OnboardingState(
        moveStage: MoveStage.exploring,
        province: 'Ontario',
        city: '',
        arrivalMonth: '',
        immigrationStatus: null,
        members: [
          HouseholdMember(
            id: 'self',
            name: 'You',
            relationship: 'self',
            age: 30,
          ),
        ],
        priorities: {},
        showThreeAtATime: true,
      );

  Map<String, dynamic> toJson() => {
        'move_stage': moveStageToWire(moveStage),
        'province': province,
        'city': city,
        'arrival_month': arrivalMonth,
        'everyone_arrived_together': everyoneArrivedTogether,
        'immigration_status': immigrationStatus,
        'members': members.map((m) => m.toJson()).toList(),
        'priorities': priorities.toList(),
        'show_three_at_a_time': showThreeAtATime,
      };

  factory OnboardingState.fromJson(Map<String, dynamic> json) {
    final ms = moveStageFromWire(json['move_stage']?.toString());
    return OnboardingState(
      moveStage: ms,
      province: (json['province'] ?? 'Ontario').toString(),
      city: (json['city'] ?? '').toString(),
      arrivalMonth: (json['arrival_month'] ?? '').toString(),
      everyoneArrivedTogether: json['everyone_arrived_together'] != false,
      immigrationStatus: json['immigration_status']?.toString(),
      members: ((json['members'] as List?) ?? const [])
          .whereType<Map>()
          .map((m) => HouseholdMember.fromJson(Map<String, dynamic>.from(m)))
          .toList(),
      priorities: ((json['priorities'] as List?) ?? const [])
          .map((e) => e.toString())
          .toSet(),
      showThreeAtATime: json['show_three_at_a_time'] != false,
    );
  }

  Map<String, dynamic> toApiPayload() => {
        'province': province,
        'city': city,
        'move_stage': moveStageToWire(moveStage),
        'arrival_month': arrivalMonth,
        'priorities': priorities.toList(),
        'pace': showThreeAtATime ? 'step' : 'everything',
        'members': members
            .map((m) => {
                  'name': m.name,
                  'relationship': m.relationship,
                  'age': m.age,
                  'is_student': m.isStudent,
                  if (m.profession != null) 'profession': m.profession,
                })
            .toList(),
      };

  OnboardingState copyWith({
    MoveStage? moveStage,
    String? province,
    String? city,
    String? arrivalMonth,
    bool? everyoneArrivedTogether,
    String? immigrationStatus,
    List<HouseholdMember>? members,
    Set<String>? priorities,
    bool? showThreeAtATime,
  }) {
    return OnboardingState(
      moveStage: moveStage ?? this.moveStage,
      province: province ?? this.province,
      city: city ?? this.city,
      arrivalMonth: arrivalMonth ?? this.arrivalMonth,
      everyoneArrivedTogether:
          everyoneArrivedTogether ?? this.everyoneArrivedTogether,
      immigrationStatus: immigrationStatus ?? this.immigrationStatus,
      members: members ?? this.members,
      priorities: priorities ?? this.priorities,
      showThreeAtATime: showThreeAtATime ?? this.showThreeAtATime,
    );
  }
}

class OnboardingNotifier extends StateNotifier<OnboardingState> {
  OnboardingNotifier(this._store) : super(OnboardingState.demo()) {
    final raw = _store.getString(_storageKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        state = OnboardingState.fromJson(
          Map<String, dynamic>.from(jsonDecode(raw) as Map),
        );
        return;
      } catch (_) {
        // fall through to defaults
      }
    }
    state = AppEnv.isDemoOrTest
        ? OnboardingState.demo()
        : OnboardingState.real();
  }

  static const _storageKey = 'settle_onboarding_state_v1';
  final LocalStore _store;

  void _save() {
    _store.setString(_storageKey, jsonEncode(state.toJson()));
  }

  void setMoveStage(MoveStage stage) {
    state = state.copyWith(moveStage: stage);
    _save();
  }

  void setDestination({
    required String province,
    required String city,
    required String arrivalMonth,
    required bool everyoneTogether,
  }) {
    state = state.copyWith(
      province: province,
      city: city,
      arrivalMonth: arrivalMonth,
      everyoneArrivedTogether: everyoneTogether,
    );
    _save();
  }

  void setStatus(String? status) {
    state = state.copyWith(immigrationStatus: status);
    _save();
  }

  void addMember(HouseholdMember member) {
    final exists = state.members.any((m) => m.id == member.id);
    state = state.copyWith(
      members: exists
          ? state.members.map((m) => m.id == member.id ? member : m).toList()
          : [...state.members, member],
    );
    _save();
  }

  void updateMember(HouseholdMember member) {
    state = state.copyWith(
      members: state.members.map((m) => m.id == member.id ? member : m).toList(),
    );
    _save();
  }

  void removeMember(String id) {
    state = state.copyWith(
      members: state.members.where((m) => m.id != id).toList(),
    );
    _save();
  }

  void togglePriority(String priority) {
    final next = Set<String>.from(state.priorities);
    if (next.contains(priority)) {
      next.remove(priority);
    } else {
      if (next.length < 3) {
        next.add(priority);
      }
    }
    state = state.copyWith(priorities: next);
    _save();
  }

  void setPriorities(Set<String> priorities) {
    state = state.copyWith(priorities: Set<String>.from(priorities));
    _save();
  }

  void setDisplayMode(bool threeAtATime) {
    state = state.copyWith(showThreeAtATime: threeAtATime);
    _save();
  }

  /// Clear personal answers when a user signs out (next signup starts fresh).
  void resetForNewUser() {
    state = AppEnv.isDemoOrTest ? OnboardingState.demo() : OnboardingState.real();
    _save();
  }

  /// Update local state with household returned by the backend.
  void applyHouseholdFromServer(Map<String, dynamic> household) {
    if (household['province'] != null) {
      state = state.copyWith(
        province: (household['province'] ?? state.province).toString(),
      );
    }
    final membersRaw = (household['members'] as List?) ?? const [];
    final members = membersRaw
        .whereType<Map>()
        .map((m) => HouseholdMember.fromJson(Map<String, dynamic>.from(m)))
        .toList();
    final city = (household['city'] ?? '').toString();
    final arrival = (household['arrival_month'] ?? '').toString();
    state = OnboardingState(
      moveStage: moveStageFromWire(household['move_stage']?.toString()),
      province: _provinceNameFromCode((household['province'] ?? 'ON').toString()),
      city: city.isNotEmpty ? city : state.city,
      arrivalMonth: arrival.isNotEmpty && arrival.length >= 7
          ? _monthLabel(DateTime.tryParse(arrival) ?? DateTime.now())
          : state.arrivalMonth,
      everyoneArrivedTogether: state.everyoneArrivedTogether,
      immigrationStatus: state.immigrationStatus,
      members: members.isNotEmpty ? members : state.members,
      priorities: ((household['priorities'] as List?) ?? state.priorities.toList())
          .map((e) => e.toString())
          .toSet(),
      showThreeAtATime: (household['pace'] ?? 'step') != 'everything',
    );
    _save();
  }

  static String _provinceNameFromCode(String code) => switch (code.toUpperCase()) {
        'ON' => 'Ontario',
        'BC' => 'British Columbia',
        'AB' => 'Alberta',
        'QC' => 'Quebec',
        'MB' => 'Manitoba',
        'SK' => 'Saskatchewan',
        'NS' => 'Nova Scotia',
        'NB' => 'New Brunswick',
        'NL' => 'Newfoundland and Labrador',
        'PE' => 'Prince Edward Island',
        _ => code,
      };

  static String _monthLabel(DateTime dt) {
    const months = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December',
    ];
    return '${months[dt.month - 1]} ${dt.year}';
  }
}

final onboardingProvider =
    StateNotifierProvider<OnboardingNotifier, OnboardingState>((ref) {
  return OnboardingNotifier(ref.watch(localStoreProvider));
});
