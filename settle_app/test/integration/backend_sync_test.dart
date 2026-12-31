import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:settle_app/core/config/app_env.dart';
import 'package:settle_app/core/network/api_client.dart';
import 'package:settle_app/core/services/api_service.dart';
import 'package:settle_app/core/services/backend_sync.dart';
import 'package:settle_app/features/journey/providers/journey_progress_provider.dart';
import 'package:settle_app/features/onboarding/onboarding_provider.dart';
import 'package:settle_app/features/stages/providers/stages_provider.dart';
import 'package:settle_app/features/tasks/task_detail_screen.dart';

class FakeApi extends SettleApiService {
  FakeApi() : super(ApiClient(baseUrl: 'http://127.0.0.1:1'));

  @override
  bool get enabled => true;

  @override
  Future<List<dynamic>> fetchJourney(String provinceCode) async => [
        {
          'id': 's1',
          'key': 'paperwork',
          'title': 'Paperwork',
          'description': 'IDs and numbers',
          'stream': 'settling',
          'sort_order': 2,
          'tasks': [
            {
              'id': 't1',
              'key': 'sin',
              'title': 'Apply for your SIN',
              'summary': 'Service Canada',
              'design_screen': 'TaskSIN',
              'location_mode': 'nearby',
              'sort_order': 1,
            },
            {
              'id': 't2',
              'key': 'cra',
              'title': 'Set up CRA account',
              'summary': 'Online',
              'design_screen': 'TaskCRA',
              'location_mode': 'online',
              'sort_order': 2,
            },
          ],
        }
      ];

  @override
  Future<Map<String, dynamic>> fetchExplore() async => {
        'places': [
          {
            'id': 'p1',
            'key': 'explore-kariya',
            'name': 'Kariya Park',
            'category': 'Explore places',
            'category_key': 'explore-places',
            'city': 'Mississauga',
            'address': '',
            'lat': 43.59,
            'lng': -79.64,
            'coord_verified': false,
            'details': {'Cost': 'Free'},
            'blocks': [],
            'source': null,
          }
        ],
        'events': [],
        'passes': [],
        'offers': [],
      };

  @override
  Future<List<dynamic>> fetchPathways() async => [
        {
          'id': 'pw1',
          'key': 'nurse',
          'profession': 'Registered nurse',
          'title': 'Registered nurse',
          'province': 'ON',
          'regulated': true,
          'regulator': 'CNO',
        }
      ];

  @override
  Future<Map<String, dynamic>> fetchPlan() async => _plan;

  @override
  Future<Map<String, dynamic>> completeOnboarding(Map<String, dynamic> payload) async => {
        'token': 'fake-token',
        'household': {
          'id': 'h1',
          'province': 'ON',
          'city': 'Mississauga',
          'move_stage': 'arrived',
          'arrival_month': '2026-09-01',
          'priorities': ['Paperwork & IDs'],
          'pace': 'step',
          'members': [
            {'id': 'm1', 'nickname': 'Amina', 'role': 'adult', 'relationship': 'self', 'age_range': '18+'}
          ],
        },
        'plan': _plan,
      };

  @override
  Future<Map<String, dynamic>> updateTaskState(
    String taskKey, {
    required String state,
    String? memberId,
    String? memberName,
    String? snoozedUntil,
    String? doneAt,
  }) async {
    final updated = Map<String, dynamic>.from(_plan);
    final stages = (updated['stages'] as List).map((s) {
      final st = Map<String, dynamic>.from(s as Map);
      final tasks = (st['tasks'] as List).map((t) {
        final task = Map<String, dynamic>.from(t as Map);
        if (task['key'] == taskKey) {
          task['state'] = state;
          task['done'] = state == 'done';
          task['members'] = (task['members'] as List).map((m) {
            final mm = Map<String, dynamic>.from(m as Map);
            if (memberName == null || mm['member_name'] == memberName) {
              mm['state'] = state;
              mm['locked'] = false;
            }
            return mm;
          }).toList();
        }
        return task;
      }).toList();
      st['tasks'] = tasks;
      return st;
    }).toList();
    updated['stages'] = stages;
    return {'task_key': taskKey, 'state': state, 'plan': updated};
  }

  @override
  Future<Map<String, dynamic>?> fetchTaskDetail(String key,
      {String province = 'ON', double? lat, double? lng}) async {
    if (key != 'sin') return null;
    return {
      'id': 't1',
      'key': 'sin',
      'title': 'Remote SIN title',
      'summary': 'Service Canada',
      'stage': 'paperwork',
      'stage_title': 'Paperwork',
      'province': 'All',
      'status': 'published',
      'why': ['You told us: permanent resident'],
      'location_mode': 'nearby',
      'applies_to': '',
      'design_screen': 'TaskSIN',
      'blocks': [
        {
          'id': 'b1',
          'type': 'glance',
          'data': {
            'rows': [
              {'label': 'Cost', 'value': 'Free'},
              {'label': 'Where', 'value': 'Service Canada'},
            ]
          }
        },
        {
          'id': 'b2',
          'type': 'steps',
          'data': {'items': ['Check documents', 'Apply online']}
        },
        {
          'id': 'b3',
          'type': 'warning',
          'data': {'text': 'General information only.'}
        },
      ],
      'checklist': [
        {'id': 'c1', 'text': 'Status document', 'per_person': true, 'sort_order': 0}
      ],
      'nearby': [],
      'official_source': {'publisher': 'Canada.ca', 'title': 'SIN', 'url': '', 'last_verified': null},
    };
  }

  static final Map<String, dynamic> _plan = {
    'summary': {'total': 2, 'done': 0, 'percent': 0},
    'members': [
      {'id': 'm1', 'name': 'Amina', 'role': 'adult', 'total': 2, 'done': 0, 'percent': 0}
    ],
    'today': [
      {'key': 'sin', 'title': 'Apply for your SIN', 'design_screen': 'TaskSIN', 'why': ['Needed to work']}
    ],
    'household': {'id': 'h1', 'province': 'ON', 'city': 'Mississauga'},
    'stages': [
      {
        'id': 's1',
        'key': 'paperwork',
        'title': 'Paperwork',
        'description': 'IDs and numbers',
        'stream': 'settling',
        'sort_order': 2,
        'tasks': [
          {
            'id': 't1',
            'key': 'sin',
            'title': 'Apply for your SIN',
            'summary': 'Service Canada',
            'design_screen': 'TaskSIN',
            'state': 'todo',
            'done': false,
            'why': ['Needed to work'],
            'requires': [],
            'members': [
              {'member_id': 'm1', 'member_name': 'Amina', 'state': 'todo', 'locked': false, 'done_at': null}
            ],
          },
          {
            'id': 't2',
            'key': 'cra',
            'title': 'Set up CRA account',
            'summary': 'Online',
            'design_screen': 'TaskCRA',
            'state': 'todo',
            'done': false,
            'why': [],
            'requires': ['sin'],
            'members': [
              {'member_id': 'm1', 'member_name': 'Amina', 'state': 'todo', 'locked': true, 'done_at': null}
            ],
          },
        ],
      }
    ],
  };
}

void main() {
  tearDown(() => AppEnv.forceBackend = null);

  test('bootstrap maps journey/explore/pathways providers', () async {
    AppEnv.forceBackend = true;
    final container = ProviderContainer(overrides: [
      settleApiProvider.overrideWithValue(FakeApi()),
    ]);
    addTearDown(container.dispose);
    await container.read(backendSyncProvider).bootstrap();

    final stages = container.read(stagesProvider);
    expect(stages, isNotEmpty);
    expect(stages.first.tasks.first.title, 'Apply for your SIN');
    expect(container.read(taskKeyResolverProvider)['TaskSIN'], 'sin');
    expect(container.read(exploreRemoteProvider)?['places'], isNotEmpty);
    expect(container.read(pathwaysRemoteProvider), isNotEmpty);
  });

  test('completeOnboarding syncs household, plan and task states', () async {
    AppEnv.forceBackend = true;
    final container = ProviderContainer(overrides: [
      settleApiProvider.overrideWithValue(FakeApi()),
    ]);
    addTearDown(container.dispose);
    await container.read(backendSyncProvider).completeOnboarding();

    final onboarding = container.read(onboardingProvider);
    expect(onboarding.members.map((m) => m.name), contains('Amina'));
    expect(onboarding.city, 'Mississauga');
    expect(container.read(taskKeyResolverProvider)['TaskCRA'], 'cra');
    expect(container.read(stagesProvider).first.title, 'Paperwork');
    expect(container.read(planSummaryProvider)?['summary']?['total'], 2);
    // Sync a done task through the fake backend.
    await container.read(backendSyncProvider).syncTaskState(
          title: 'Apply for your SIN',
          state: 'done',
          members: {'Amina'},
          date: DateTime(2026, 9, 20),
        );
    expect(container.read(taskDoneProvider), contains('apply for your sin'));
    expect(container.read(taskMemberDoneProvider)['apply for your sin'], contains('Amina'));
  });

  testWidgets('TaskDetailScreen replaces bundled task with remote content', (tester) async {
    AppEnv.forceBackend = true;
    await tester.pumpWidget(ProviderScope(
      overrides: [
        settleApiProvider.overrideWithValue(FakeApi()),
      ],
      child: const MaterialApp(home: TaskDetailScreen(taskId: 'TaskSIN')),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Remote SIN title'), findsOneWidget);
    expect(find.text('Status document'), findsOneWidget);
    expect(find.text('Check documents'), findsOneWidget);
    expect(find.text('Official source · Canada.ca'), findsOneWidget);
  });
}
