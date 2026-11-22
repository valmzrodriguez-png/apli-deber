import 'package:aplideber/core/constants/app_constants.dart';
import 'package:aplideber/data/models/academic_task.dart';
import 'package:aplideber/data/models/app_settings.dart';
import 'package:aplideber/data/models/cat_position.dart';
import 'package:aplideber/data/models/group_cat_comment.dart';
import 'package:aplideber/data/models/group_chat_message.dart';
import 'package:aplideber/data/models/group_member.dart';
import 'package:aplideber/data/models/group_snapshot.dart';
import 'package:aplideber/data/models/study_material.dart';
import 'package:aplideber/data/models/subject.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Subject', () {
    const Subject subject = Subject(
      id: 'subject-1',
      name: 'Matemáticas',
      colorValue: 0xFF5B4BDB,
      weekdays: <int>[1, 3, 5],
      startTime: '07:30',
      endTime: '09:00',
    );

    test('serializa y restaura sin pérdida de datos', () {
      final Subject restored = Subject.fromJson(subject.toJson());

      expect(restored.id, subject.id);
      expect(restored.name, subject.name);
      expect(restored.colorValue, subject.colorValue);
      expect(restored.weekdays, subject.weekdays);
      expect(restored.startTime, subject.startTime);
      expect(restored.endTime, subject.endTime);
    });

    test('genera etiquetas legibles y minutos del horario', () {
      expect(subject.daysLabel, 'Lun, Mié, Vie');
      expect(subject.timeLabel, '07:30 - 09:00');
      expect(subject.scheduleLabel, 'Lun, Mié, Vie · 07:30 - 09:00');
      expect(subject.startMinutes, 450);
      expect(subject.endMinutes, 540);
    });

    test('fromJson tolera datos inválidos y filtra días fuera de rango', () {
      final Subject restored = Subject.fromJson(<String, dynamic>{
        'weekdays': <dynamic>[0, 2, 8, 5],
        'startTime': 'sin-formato',
        'endTime': null,
      });

      expect(restored.id, isEmpty);
      expect(restored.name, 'Materia');
      expect(restored.colorValue, AppConstants.subjectColors.first);
      expect(restored.weekdays, <int>[2, 5]);
      expect(restored.startTime, 'sin-formato');
      expect(restored.endTime, '08:30');
      expect(restored.startMinutes, 0);
    });

    test('copyWith conserva el id y reemplaza solo lo indicado', () {
      final Subject copy = subject.copyWith(name: 'Física', weekdays: <int>[2]);

      expect(copy.id, subject.id);
      expect(copy.name, 'Física');
      expect(copy.weekdays, <int>[2]);
      expect(copy.startTime, subject.startTime);
      expect(copy.colorValue, subject.colorValue);
    });
  });

  group('AcademicTask', () {
    final DateTime dueAt = DateTime(2030, 5, 20, 14, 30);
    final DateTime createdAt = DateTime(2030, 5, 1, 8, 0);
    final DateTime completedAt = DateTime(2030, 5, 19, 18, 0);

    final AcademicTask task = AcademicTask(
      id: 'task-1',
      title: 'Resolver ejercicios',
      description: 'Capítulo 4',
      subjectId: 'subject-1',
      dueAt: dueAt,
      isCompleted: false,
      completedAt: null,
      reminderMinutesBefore: 30,
      notificationId: 1234,
      createdAt: createdAt,
    );

    test('serializa y restaura fechas y valores opcionales', () {
      final AcademicTask restored = AcademicTask.fromJson(task.toJson());

      expect(restored.id, task.id);
      expect(restored.title, task.title);
      expect(restored.description, task.description);
      expect(restored.subjectId, task.subjectId);
      expect(restored.dueAt, dueAt);
      expect(restored.isCompleted, isFalse);
      expect(restored.completedAt, isNull);
      expect(restored.reminderMinutesBefore, 30);
      expect(restored.notificationId, 1234);
      expect(restored.createdAt, createdAt);
    });

    test('serializa completedAt cuando la tarea está completada', () {
      final AcademicTask completed = task.copyWith(
        isCompleted: true,
        completedAt: completedAt,
      );
      final AcademicTask restored = AcademicTask.fromJson(completed.toJson());

      expect(restored.isCompleted, isTrue);
      expect(restored.completedAt, completedAt);
    });

    test('calcula la fecha del recordatorio', () {
      expect(task.reminderDate, DateTime(2030, 5, 20, 14, 0));
    });

    test('detecta tareas vencidas solo si no están completadas', () {
      final AcademicTask overdue = task.copyWith(
        dueAt: DateTime.now().subtract(const Duration(days: 1)),
      );

      expect(overdue.isOverdue, isTrue);
      expect(overdue.copyWith(isCompleted: true).isOverdue, isFalse);
      expect(task.isOverdue, isFalse);
    });

    test('detecta tareas que vencen hoy', () {
      final AcademicTask today = task.copyWith(dueAt: DateTime.now());

      expect(today.isDueToday, isTrue);
      expect(task.isDueToday, isFalse);
    });

    test('copyWith permite limpiar completedAt', () {
      final AcademicTask completed = task.copyWith(
        isCompleted: true,
        completedAt: completedAt,
      );
      final AcademicTask reopened = completed.copyWith(
        isCompleted: false,
        clearCompletedAt: true,
      );

      expect(reopened.completedAt, isNull);
      expect(reopened.isCompleted, isFalse);
    });

    test('fromJson usa valores por defecto ante datos incompletos', () {
      final AcademicTask restored = AcademicTask.fromJson(<String, dynamic>{
        'id': 'task-2',
      });

      expect(restored.title, 'Tarea');
      expect(restored.description, isEmpty);
      expect(restored.isCompleted, isFalse);
      expect(restored.reminderMinutesBefore, 30);
      expect(restored.notificationId, greaterThan(0));
    });

    test('asigna ids de notificación distintos a tareas legacy', () {
      final AcademicTask first = AcademicTask.fromJson(<String, dynamic>{
        'id': 'legacy-1',
      });
      final AcademicTask second = AcademicTask.fromJson(<String, dynamic>{
        'id': 'legacy-2',
      });

      expect(first.notificationId, greaterThan(0));
      expect(second.notificationId, greaterThan(0));
      expect(first.notificationId, isNot(second.notificationId));
    });
  });

  group('AppSettings', () {
    test('sanea opciones antiguas que romperían los desplegables', () {
      final AppSettings settings = AppSettings.fromJson(<String, dynamic>{
        'defaultReminderMinutes': 15,
        'notificationTone': 'tono-antiguo',
        'alarmSound': 'personalizado',
        'widgetSize': 'gigante',
        'widgetColorValue': 0,
        'customAlarmPath': '  /tonos/alarma.mp3  ',
      });

      expect(settings.defaultReminderMinutes, 30);
      expect(settings.notificationTone, 'predeterminado');
      expect(settings.alarmSound, 'alarma');
      expect(settings.widgetSize, 'medium');
      expect(settings.widgetColorValue, AppConstants.subjectColors.first);
      expect(settings.customAlarmPath, '/tonos/alarma.mp3');
    });

    test('conserva opciones válidas y valores personalizados', () {
      const AppSettings settings = AppSettings(
        defaultReminderMinutes: 60,
        notificationTone: 'suave',
        alarmSound: 'campana',
        widgetSize: 'expanded',
        widgetColorValue: 0xFF00B894,
        customAlarmPath: '/tonos/gato.mp3',
      );

      final AppSettings restored = AppSettings.fromJson(settings.toJson());

      expect(restored.defaultReminderMinutes, 60);
      expect(restored.notificationTone, 'suave');
      expect(restored.alarmSound, 'campana');
      expect(restored.widgetSize, 'expanded');
      expect(restored.widgetColorValue, 0xFF00B894);
      expect(restored.customAlarmPath, '/tonos/gato.mp3');
    });
  });

  group('MindMapNode', () {
    test('genera un mapa Mermaid válido y escapa etiquetas', () {
      const MindMapNode map = MindMapNode(
        title: 'Tema (1)',
        children: <MindMapNode>[
          MindMapNode(title: 'Idea "clave"'),
          MindMapNode(
            title: 'Sub\nnivel',
            children: <MindMapNode>[MindMapNode(title: 'Detalle')],
          ),
        ],
      );

      final String mermaid = map.toMermaid();

      expect(mermaid, startsWith('mindmap\n  root(("Tema 1"))'));
      expect(mermaid, contains('  Idea clave'));
      expect(mermaid, contains('  Sub nivel'));
      expect(mermaid, contains('    Detalle'));
      expect(mermaid, isNot(contains('"clave"')));
      expect(mermaid, isNot(contains('\\n')));
    });

    test('usa una etiqueta segura cuando el título está vacío', () {
      const MindMapNode map = MindMapNode(title: '  ');

      expect(map.toMermaid(), contains('root(("Idea"))'));
    });
  });

  group('Datos grupales compatibles', () {
    test('completedBy tolera tareas antiguas y conserva los miembros', () {
      final AcademicTask legacy = AcademicTask.fromJson(<String, dynamic>{
        'id': 'task-1',
        'title': 'Tarea',
        'scope': 'group',
      });
      expect(legacy.completedBy, isEmpty);

      final AcademicTask restored = AcademicTask.fromJson(
        legacy.copyWith(completedBy: <String>['ana-id', 'beto-id']).toJson(),
      );
      expect(restored.completedBy, <String>['ana-id', 'beto-id']);
    });

    test('el snapshot conserva mensajes, gato y comentarios', () {
      final GroupSnapshot snapshot = GroupSnapshot.fromJson(
        <String, dynamic>{
          'code': 'WTGDED',
          'revision': 2,
          'members': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'ana-id',
              'name': 'Ana',
              'email': 'ana@example.com',
              'catName': 'Misu',
              'catStyleId': 'orange',
              'catComments': <Map<String, dynamic>>[
                <String, dynamic>{
                  'id': 'comment-1',
                  'memberId': 'beto-id',
                  'memberName': 'Beto',
                  'text': 'Buen trabajo',
                  'createdAt': '2026-01-01T12:00:00.000Z',
                },
              ],
            },
          ],
          'tasks': <dynamic>[],
          'messages': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'message-1',
              'memberId': 'ana-id',
              'memberName': 'Ana',
              'text': 'Hola',
              'createdAt': '2026-01-01T12:00:00.000Z',
            },
          ],
        },
        fallbackCode: 'WTGDED',
      );

      expect(snapshot.messages.single.text, 'Hola');
      expect(snapshot.messages.single.memberName, 'Ana');
      expect(snapshot.members.single.displayCatName, 'Misu');
      expect(snapshot.members.single.catStyleId, 'orange');
      expect(snapshot.members.single.catComments.single.text, 'Buen trabajo');
      expect(
        snapshot.members.single.catComments.single,
        isA<GroupCatComment>(),
      );
      expect(snapshot.messages.single, isA<GroupChatMessage>());
      expect(GroupMember.fromJson(<String, dynamic>{
        'id': 'legacy-id',
      }).displayCatName, 'Gatito');
    });
  });

  group('CatPosition', () {
    test('limita coordenadas y tolera datos inválidos', () {
      final CatPosition restored = CatPosition.fromJson(<String, dynamic>{
        'x': 4,
        'y': 'no-numero',
      });

      expect(restored.x, 1);
      expect(restored.y, CatPosition.defaultY);
      expect(
        const CatPosition(x: -2, y: 3).clamped.x,
        0,
      );
      expect(const CatPosition(x: -2, y: 3).clamped.y, 1);
    });

    test('serializa la posición elegida', () {
      const CatPosition position = CatPosition(x: 0.35, y: 0.6);
      final CatPosition restored = CatPosition.fromJson(position.toJson());

      expect(restored.x, closeTo(0.35, 0.001));
      expect(restored.y, closeTo(0.6, 0.001));
    });
  });
}
