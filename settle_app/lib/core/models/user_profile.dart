enum MoveStage {
  exploring,
  waiting,
  approved,
  arrivedUnder3Months,
  settled3Plus,
}

enum TaskState {
  open,
  locked,
  done,
  snoozed,
  dismissed,
}

class HouseholdMember {
  final String id;
  final String name;
  final String relationship; // self, partner, child, adultChild
  final int age;
  final bool isStudent;
  final String? profession;

  const HouseholdMember({
    required this.id,
    required this.name,
    required this.relationship,
    required this.age,
    this.isStudent = false,
    this.profession,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'relationship': relationship,
        'age': age,
        'is_student': isStudent,
        if (profession != null) 'profession': profession,
      };

  factory HouseholdMember.fromJson(Map<String, dynamic> json) {
    return HouseholdMember(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? json['nickname'] ?? 'Member').toString(),
      relationship: (json['relationship'] ?? 'adult').toString(),
      age: _ageFromRange(json['age'] ?? json['age_range']),
      isStudent: json['is_student'] == true ||
          json['isStudent'] == true ||
          json['relationship'] == 'adultChild' ||
          json['role'] == 'student',
      profession: json['profession']?.toString(),
    );
  }

  static int _ageFromRange(dynamic value) {
    if (value is int) return value;
    final text = (value ?? '').toString();
    final digits = RegExp(r'\d+').allMatches(text).map((m) => int.parse(m.group(0)!)).toList();
    if (digits.isEmpty) return 30;
    if (digits.length >= 2) return ((digits[0] + digits[1]) / 2).round();
    return digits.first;
  }
}

String moveStageToWire(MoveStage stage) => switch (stage) {
      MoveStage.exploring => 'exploring',
      MoveStage.waiting => 'waiting',
      MoveStage.approved => 'approved',
      MoveStage.arrivedUnder3Months => 'arrived',
      MoveStage.settled3Plus => 'settled',
    };

MoveStage moveStageFromWire(String? value) => switch ((value ?? '').toLowerCase()) {
      'exploring' => MoveStage.exploring,
      'waiting' => MoveStage.waiting,
      'approved' => MoveStage.approved,
      'settled' => MoveStage.settled3Plus,
      _ => MoveStage.arrivedUnder3Months,
    };

class UserProfile {
  final String id;
  final String name;
  final MoveStage stage;
  final String province; // e.g. "ON", "BC", "QC", "MB"
  final String city;
  final String? status; // optional immigration status
  final List<HouseholdMember> members;
  final bool hasFiledTaxReturn;
  final bool hasRegisteredSchool;

  const UserProfile({
    required this.id,
    required this.name,
    required this.stage,
    required this.province,
    required this.city,
    this.status,
    this.members = const [],
    this.hasFiledTaxReturn = false,
    this.hasRegisteredSchool = false,
  });
}

class PlannedTask {
  final String id;
  final String title;
  final int stageNumber;
  final TaskState state;
  final String whyYouSeeThis;
  final String? lockedReason;
  final String? assignedMemberId;

  const PlannedTask({
    required this.id,
    required this.title,
    required this.stageNumber,
    required this.state,
    required this.whyYouSeeThis,
    this.lockedReason,
    this.assignedMemberId,
  });
}

