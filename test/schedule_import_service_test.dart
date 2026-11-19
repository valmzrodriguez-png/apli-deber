import 'package:aplideber/data/models/subject.dart';
import 'package:aplideber/services/schedule_import_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const ScheduleImportService service = ScheduleImportService();

  test('extrae nombres reales y agrupa los días de cada materia', () {
    final ScheduleImportResult result = service.extractFromText('''
Horario
Lunes 07:00 - 08:30 Matemáticas
Miércoles 07:00 - 08:30 Matemáticas
Martes 09:00 - 10:30 Física
''');

    expect(result.subjects, hasLength(2));
    final Subject math = result.subjects.firstWhere(
      (Subject subject) => subject.name == 'Matemáticas',
    );
    final Subject physics = result.subjects.firstWhere(
      (Subject subject) => subject.name == 'Física',
    );

    expect(math.weekdays, <int>[1, 3]);
    expect(math.startTime, '07:00');
    expect(math.endTime, '08:30');
    expect(math.daySchedules.keys, <int>[1, 3]);
    expect(physics.weekdays, <int>[2]);
    expect(physics.startTime, '09:00');
    expect(physics.endTime, '10:30');
    expect(
      result.subjects.map((Subject subject) => subject.name),
      isNot(contains(startsWith('Materia'))),
    );
  });

  test('conserva el nombre cuando el OCR lo separa de la hora', () {
    final ScheduleImportResult result = service.extractFromText('''
Química
Lunes 10:00 - 11:30
Jueves 10:00 - 12:00
''');

    expect(result.subjects, hasLength(1));
    final Subject chemistry = result.subjects.single;
    expect(chemistry.name, 'Química');
    expect(chemistry.weekdays, <int>[1, 4]);
    expect(chemistry.daySchedules[1]?.startTime, '10:00');
    expect(chemistry.daySchedules[1]?.endTime, '11:30');
    expect(chemistry.daySchedules[4]?.startTime, '10:00');
    expect(chemistry.daySchedules[4]?.endTime, '12:00');
    expect(chemistry.startTime, '10:00');
    expect(chemistry.endTime, '11:30');
  });

  test('no inventa materias cuando no hay un nombre real', () {
    final ScheduleImportResult result = service.extractFromText('''
Lunes 07:00 - 08:30
Miércoles 09:00 - 10:00
''');

    expect(result.subjects, isEmpty);
  });

  test('ignora encabezados y datos de aula', () {
    final ScheduleImportResult result = service.extractFromText('''
Materia Día Hora Aula
Lunes 07:00 - 08:30 Biología Aula 204
Martes 09:00 - 10:30 Historia
''');

    expect(result.subjects.map((Subject subject) => subject.name), <String>[
      'Biología',
      'Historia',
    ]);
    expect(result.subjects.first.weekdays, <int>[1]);
    expect(result.subjects.last.weekdays, <int>[2]);
  });
}
