import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:uuid/uuid.dart';

import '../core/constants/app_constants.dart';
import '../data/models/subject.dart';

class ScheduleImportException implements Exception {
  ScheduleImportException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ScheduleImportResult {
  const ScheduleImportResult({required this.subjects, required this.rawText});

  final List<Subject> subjects;
  final String rawText;
}

class ScheduleImportService {
  const ScheduleImportService();

  Future<ScheduleImportResult> extractFromImage(String path) async {
    final TextRecognizer recognizer = TextRecognizer(
      script: TextRecognitionScript.latin,
    );
    try {
      final InputImage image = InputImage.fromFilePath(path);
      final RecognizedText recognized = await recognizer.processImage(image);
      final String text = recognized.text.trim();
      if (text.isEmpty) {
        throw ScheduleImportException(
          'No se detectó texto en la imagen. Intenta con una foto más nítida '
          'o agrega las materias manualmente.',
        );
      }
      return extractFromText(text);
    } catch (error) {
      if (error is ScheduleImportException) rethrow;
      throw ScheduleImportException(
        'No se pudo leer la imagen del horario. Puedes escribir las materias '
        'manualmente.',
      );
    } finally {
      await recognizer.close();
    }
  }

  ScheduleImportResult extractFromText(String text) {
    final List<Subject> subjects = parseSubjects(text);
    return ScheduleImportResult(subjects: subjects, rawText: text);
  }

  List<Subject> parseSubjects(String text) {
    const Uuid uuid = Uuid();
    final Map<String, _SubjectAccumulator> accumulator =
        <String, _SubjectAccumulator>{};
    String currentName = '';

    for (final String rawLine in text.split(RegExp(r'[\r\n]+'))) {
      final String line = rawLine.trim();
      if (line.isEmpty) continue;

      final List<int> days = _detectDays(line);
      final RegExpMatch? timeMatch = _timePattern.firstMatch(line);

      if (timeMatch == null) {
        final String candidate = _cleanName(line);
        if (candidate.isNotEmpty && !_isHeader(candidate)) {
          currentName = candidate;
        }
        continue;
      }

      final String withoutTime = line.replaceRange(
        timeMatch.start,
        timeMatch.end,
        ' ',
      );
      String name = _cleanName(withoutTime);
      if (name.isEmpty || _isHeader(name)) {
        name = currentName;
      }
      if (name.isEmpty) {
        // Sin nombre real no inventamos "Materia 1": el usuario podrá
        // completarlo a mano en la pantalla de importación.
        continue;
      }
      currentName = name;

      final String start = _formatTime(
        int.tryParse(timeMatch.group(1) ?? '') ?? 7,
        int.tryParse(timeMatch.group(2) ?? '') ?? 0,
      );
      final String end = _formatTime(
        int.tryParse(timeMatch.group(3) ?? '') ?? 8,
        int.tryParse(timeMatch.group(4) ?? '') ?? 30,
      );

      final List<int> nameDays = _detectDays(currentName);
      final List<int> effectiveDays = days.isNotEmpty
          ? days
          : (nameDays.isNotEmpty ? nameDays : <int>[1]);

      final String key = _normalize(currentName);
      final SubjectTimeSlot slot = SubjectTimeSlot(
        startTime: start,
        endTime: end,
      );
      final _SubjectAccumulator? existing = accumulator[key];
      if (existing == null) {
        accumulator[key] = _SubjectAccumulator(
          name: currentName,
          schedules: <int, SubjectTimeSlot>{
            for (final int day in effectiveDays) day: slot,
          },
        );
      } else {
        for (final int day in effectiveDays) {
          existing.schedules[day] = slot;
        }
      }
    }

    final List<Subject> subjects = <Subject>[];
    int colorIndex = 0;
    for (final _SubjectAccumulator item in accumulator.values) {
      final List<int> days = item.schedules.keys.toList()..sort();
      final SubjectTimeSlot firstSlot = item.schedules.isNotEmpty
          ? item.schedules[days.first]!
          : const SubjectTimeSlot(startTime: '07:00', endTime: '08:30');
      subjects.add(
        Subject(
          id: uuid.v4(),
          name: item.name,
          colorValue: AppConstants
              .subjectColors[colorIndex % AppConstants.subjectColors.length],
          weekdays: days.isEmpty ? <int>[1] : days,
          startTime: firstSlot.startTime,
          endTime: firstSlot.endTime,
          daySchedules: Map<int, SubjectTimeSlot>.from(item.schedules),
        ),
      );
      colorIndex++;
    }
    return subjects;
  }

  static final RegExp _timePattern = RegExp(
    r'(\d{1,2})[:.](\d{2})\s*(?:-|–|—|a|to|hasta)\s*(\d{1,2})[:.](\d{2})',
    caseSensitive: false,
  );

  static const Map<String, int> _dayKeywords = <String, int>{
    'lunes': 1,
    'lun': 1,
    'martes': 2,
    'mar': 2,
    'miercoles': 3,
    'mie': 3,
    'jueves': 4,
    'jue': 4,
    'viernes': 5,
    'vie': 5,
    'sabado': 6,
    'sab': 6,
    'domingo': 7,
    'dom': 7,
  };

  static List<int> _detectDays(String line) {
    final String normalized = _normalize(line);
    final Set<int> days = <int>{};
    for (final MapEntry<String, int> entry in _dayKeywords.entries) {
      if (RegExp('\\b${entry.key}\\b').hasMatch(normalized)) {
        days.add(entry.value);
      }
    }
    return days.toList()..sort();
  }

  static String _cleanName(String value) {
    String result = value
        .replaceAll(RegExp(r'[|;:\t]+'), ' ')
        .replaceAll(RegExp(r'^[\s\-–—]+|[\s\-–—]+$'), ' ');
    final List<String> tokens = result.split(RegExp(r'\s+')).where((
      String token,
    ) {
      final String normalized = _normalize(
        token.replaceAll(RegExp(r'[^A-Za-zÁÉÍÓÚÜÑáéíóúüñ]'), ''),
      );
      if (normalized.isEmpty) return false;
      if (_dayKeywords.containsKey(normalized)) return false;
      return true;
    }).toList();
    result = tokens.join(' ');
    result = result
        .replaceAll(
          RegExp(
            r'(^|\s)(aula|salón|salon|profesor|profesora|docente)\b.*$',
            caseSensitive: false,
          ),
          ' ',
        )
        .replaceAll(
          RegExp(r'(^|\s)(de|a|to|hasta)\s*$', caseSensitive: false),
          '',
        )
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'^[\s:;,.]+|[\s:;,.]+$'), '')
        .trim();
    return result;
  }

  static bool _isHeader(String value) {
    final String normalized = _normalize(value);
    return normalized.isEmpty ||
        normalized == 'horario' ||
        normalized == 'dia' ||
        normalized == 'hora' ||
        normalized == 'materia' ||
        normalized == 'materias' ||
        normalized == 'asignatura' ||
        normalized == 'clase' ||
        normalized == 'hora inicio' ||
        normalized == 'hora fin' ||
        normalized == 'inicio' ||
        normalized == 'fin';
  }

  static String _normalize(String value) {
    return value
        .toLowerCase()
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u')
        .replaceAll('ü', 'u')
        .replaceAll('ñ', 'n')
        .trim();
  }

  static String _formatTime(int hour, int minute) {
    final int safeHour = hour.clamp(0, 23);
    final int safeMinute = minute.clamp(0, 59);
    return '${safeHour.toString().padLeft(2, '0')}:'
        '${safeMinute.toString().padLeft(2, '0')}';
  }
}

class _SubjectAccumulator {
  _SubjectAccumulator({required this.name, required this.schedules});

  final String name;
  final Map<int, SubjectTimeSlot> schedules;
}
