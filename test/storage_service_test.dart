import 'dart:convert';

import 'package:aplideber/data/models/academic_task.dart';
import 'package:aplideber/data/models/app_settings.dart';
import 'package:aplideber/data/models/cat_position.dart';
import 'package:aplideber/data/models/subject.dart';
import 'package:aplideber/services/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    StorageService.resetActiveAccount();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  const Subject subject = Subject(
    id: 'subject-1',
    name: 'Historia',
    colorValue: 0xFF00B894,
    weekdays: <int>[2, 4],
    startTime: '10:00',
    endTime: '11:30',
  );

  final AcademicTask task = AcademicTask(
    id: 'task-1',
    title: 'Leer capítulo 2',
    description: '',
    subjectId: subject.id,
    dueAt: DateTime(2030, 3, 10, 18, 0),
    isCompleted: false,
    completedAt: null,
    reminderMinutesBefore: 60,
    notificationId: 99,
    createdAt: DateTime(2030, 3, 1, 9, 0),
  );

  test('inicia vacío y sin onboarding completado', () async {
    final StorageService storage = await StorageService.create();

    expect(storage.loadSubjects(), isEmpty);
    expect(storage.loadTasks(), isEmpty);
    expect(storage.loadOnboardingCompleted(), isFalse);
  });

  test('guarda y recupera materias', () async {
    final StorageService storage = await StorageService.create();
    await storage.saveSubjects(<Subject>[subject]);

    final List<Subject> loaded = storage.loadSubjects();
    expect(loaded, hasLength(1));
    expect(loaded.single.name, 'Historia');
    expect(loaded.single.weekdays, <int>[2, 4]);
  });

  test('guarda y recupera tareas', () async {
    final StorageService storage = await StorageService.create();
    await storage.saveTasks(<AcademicTask>[task]);

    final List<AcademicTask> loaded = storage.loadTasks();
    expect(loaded, hasLength(1));
    expect(loaded.single.title, 'Leer capítulo 2');
    expect(loaded.single.dueAt, DateTime(2030, 3, 10, 18, 0));
    expect(loaded.single.notificationId, 99);
  });

  test('persiste la marca de onboarding', () async {
    final StorageService storage = await StorageService.create();
    await storage.saveOnboardingCompleted(true);

    final StorageService reopened = await StorageService.create();
    expect(reopened.loadOnboardingCompleted(), isTrue);
  });

  test('guarda la posición del gato por cuenta', () async {
    final StorageService storage = await StorageService.create();
    await storage.saveCatPosition(const CatPosition(x: 0.25, y: 0.75));

    StorageService.setActiveAccount('ana');
    final StorageService anaStorage = await StorageService.create();
    await anaStorage.saveCatPosition(const CatPosition(x: 0.1, y: 0.2));

    StorageService.resetActiveAccount();
    final StorageService shared = await StorageService.create();
    expect(shared.loadCatPosition().x, closeTo(0.25, 0.001));
    expect(shared.loadCatPosition().y, closeTo(0.75, 0.001));

    StorageService.setActiveAccount('ana');
    final StorageService anaReopened = await StorageService.create();
    expect(anaReopened.loadCatPosition().x, closeTo(0.1, 0.001));
    expect(anaReopened.loadCatPosition().y, closeTo(0.2, 0.001));
  });

  test('ignora JSON corrupto y registros sin id', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'aplideber_subjects_v1': 'no-es-json',
      'aplideber_tasks_v1': '[{"title":"sin id"},{"id":"ok","title":"válida"}]',
    });
    final StorageService storage = await StorageService.create();

    expect(storage.loadSubjects(), isEmpty);
    final List<AcademicTask> tasks = storage.loadTasks();
    expect(tasks, hasLength(1));
    expect(tasks.single.id, 'ok');
  });

  test('aísla materias, tareas y ajustes por cuenta activa', () async {
    final StorageService storage = await StorageService.create();
    StorageService.setActiveAccount('ana');
    await storage.saveSubjects(<Subject>[subject]);
    await storage.saveTasks(<AcademicTask>[task]);
    await storage.saveSettings(
      const AppSettings(customAlarmPath: '/ana/alarma.mp3'),
    );

    StorageService.setActiveAccount('beto');
    final StorageService beto = await StorageService.create();
    expect(beto.loadSubjects(), isEmpty);
    expect(beto.loadTasks(), isEmpty);
    expect(beto.loadSettings().customAlarmPath, isEmpty);
    await beto.saveSubjects(<Subject>[
      const Subject(
        id: 'subject-beto',
        name: 'Física',
        colorValue: 0xFF0984E3,
        weekdays: <int>[1],
        startTime: '08:00',
        endTime: '09:30',
      ),
    ]);

    StorageService.setActiveAccount('ana');
    final StorageService ana = await StorageService.create();
    expect(ana.loadSubjects().single.name, 'Historia');
    expect(ana.loadTasks().single.id, 'task-1');
    expect(ana.loadSettings().customAlarmPath, '/ana/alarma.mp3');
    expect(
      ana.loadSubjects().map((Subject item) => item.name),
      isNot(contains('Física')),
    );
  });

  test('migra los datos legacy a la cuenta activa', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'aplideber_subjects_v1': jsonEncode(<Map<String, dynamic>>[
        subject.toJson(),
      ]),
      'aplideber_tasks_v1': jsonEncode(<Map<String, dynamic>>[task.toJson()]),
      'aplideber_onboarding_v1': true,
      'aplideber_settings_v1': jsonEncode(
        const AppSettings(customAlarmPath: '/legacy/alarma.mp3').toJson(),
      ),
    });
    StorageService.setActiveAccount('primera-cuenta');
    final StorageService storage = await StorageService.create();

    await storage.migrateLegacyDataIfNeeded();

    expect(storage.loadSubjects().single.name, 'Historia');
    expect(storage.loadTasks().single.id, 'task-1');
    expect(storage.loadOnboardingCompleted(), isTrue);
    expect(storage.loadSettings().customAlarmPath, '/legacy/alarma.mp3');

    StorageService.setActiveAccount('otra-cuenta');
    final StorageService other = await StorageService.create();
    expect(other.loadSubjects(), isEmpty);
    expect(other.loadTasks(), isEmpty);
    expect(other.loadOnboardingCompleted(), isFalse);
  });
}
