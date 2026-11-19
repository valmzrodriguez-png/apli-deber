import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../data/models/study_material.dart';
import 'study_content_service.dart';

/// Servicio de generación de material de estudio con IA.
///
/// Configura las credenciales al compilar:
/// `flutter run --dart-define=APLIDEBER_AI_KEY=sk-...`
/// Opcionalmente:
/// `--dart-define=APLIDEBER_AI_URL=https://api.openai.com/v1/chat/completions`
/// `--dart-define=APLIDEBER_AI_MODEL=gpt-4o-mini`
/// `--dart-define=APLIDEBER_TRANSCRIBE_URL=https://api.openai.com/v1/audio/transcriptions`
///
/// Si no hay clave, se usa el motor local de [StudyContentService] para que la
/// app siga funcionando sin conexión y sin exponer secretos en el dispositivo.
class AiStudyService {
  AiStudyService({StudyContentService? localService})
    : _local = localService ?? StudyContentService();

  static const String _apiKey = String.fromEnvironment('APLIDEBER_AI_KEY');
  static const String _apiUrl = String.fromEnvironment(
    'APLIDEBER_AI_URL',
    defaultValue: 'https://api.openai.com/v1/chat/completions',
  );
  static const String _model = String.fromEnvironment(
    'APLIDEBER_AI_MODEL',
    defaultValue: 'gpt-4o-mini',
  );
  static const String _transcribeUrl = String.fromEnvironment(
    'APLIDEBER_TRANSCRIBE_URL',
    defaultValue: 'https://api.openai.com/v1/audio/transcriptions',
  );

  final StudyContentService _local;
  final Uuid _uuid = const Uuid();

  bool get isConfigured => _apiKey.trim().isNotEmpty;

  Future<StudyMaterial> generate({
    required String title,
    required StudyMaterialType type,
    required String fileName,
    required String sourceText,
    String? transcript,
    required List<StudyOutputType> outputs,
  }) async {
    final List<StudyOutputType> safeOutputs = outputs.isEmpty
        ? StudyOutputType.values
        : outputs;
    final String content = _buildSourceContent(sourceText, transcript);
    if (!isConfigured || content.trim().isEmpty) {
      return _local.generate(
        title: title,
        type: type,
        fileName: fileName,
        sourceText: sourceText,
        transcript: transcript,
        outputs: safeOutputs,
      );
    }

    try {
      final String prompt = _buildPrompt(
        title: title,
        type: type,
        outputs: safeOutputs,
        content: content,
      );
      final http.Response response = await http
          .post(
            Uri.parse(_apiUrl),
            headers: <String, String>{
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $_apiKey',
            },
            body: jsonEncode(<String, dynamic>{
              'model': _model,
              'temperature': 0.3,
              'messages': <Map<String, String>>[
                <String, String>{
                  'role': 'system',
                  'content':
                      'Eres un asistente académico experto en síntesis, mapas '
                      'mentales y flashcards. Respondes únicamente con JSON '
                      'válido, sin Markdown ni texto adicional.',
                },
                <String, String>{'role': 'user', 'content': prompt},
              ],
            }),
          )
          .timeout(const Duration(seconds: 45));

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('API ${response.statusCode}: ${response.body}');
      }
      final Map<String, dynamic> payload =
          jsonDecode(response.body) as Map<String, dynamic>;
      final List<dynamic> choices =
          payload['choices'] as List<dynamic>? ?? const <dynamic>[];
      if (choices.isEmpty) throw Exception('Respuesta vacía de la IA.');
      final Map<dynamic, dynamic> firstChoice =
          choices.first as Map<dynamic, dynamic>;
      final Map<dynamic, dynamic> message =
          firstChoice['message'] as Map<dynamic, dynamic>? ??
          const <dynamic, dynamic>{};
      final String raw = message['content'] as String? ?? '';
      final Map<String, dynamic> data = _decodeJson(raw);
      final StudyMaterial material = _materialFromJson(
        data: data,
        title: title,
        type: type,
        fileName: fileName,
        sourceText: content,
        outputs: safeOutputs,
      );
      final bool hasUsefulData =
          material.summary.trim().isNotEmpty ||
          material.keyPoints.isNotEmpty ||
          material.flashcards.isNotEmpty ||
          material.transcript.trim().isNotEmpty ||
          material.mindMap.children.isNotEmpty;
      return hasUsefulData
          ? material
          : _local.generate(
              title: title,
              type: type,
              fileName: fileName,
              sourceText: sourceText,
              transcript: transcript,
              outputs: safeOutputs,
            );
    } catch (error) {
      debugPrint('Falló la generación con IA, usando motor local: $error');
      return _local.generate(
        title: title,
        type: type,
        fileName: fileName,
        sourceText: sourceText,
        transcript: transcript,
        outputs: safeOutputs,
      );
    }
  }

  Future<String> transcribeAudio(String path) async {
    if (!isConfigured || path.trim().isEmpty) return '';
    try {
      final http.MultipartRequest request = http.MultipartRequest(
        'POST',
        Uri.parse(_transcribeUrl),
      )
        ..headers['Authorization'] = 'Bearer $_apiKey'
        ..fields['model'] = 'whisper-1'
        ..fields['language'] = 'es'
        ..files.add(await http.MultipartFile.fromPath('file', path));
      final http.StreamedResponse streamed = await request
          .send()
          .timeout(const Duration(minutes: 2));
      final http.Response response = await http.Response.fromStream(streamed);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('Transcripción ${response.statusCode}: ${response.body}');
      }
      final Map<String, dynamic> data =
          jsonDecode(response.body) as Map<String, dynamic>;
      return (data['text'] as String? ?? '').trim();
    } catch (error) {
      debugPrint('No se pudo transcribir el audio: $error');
      return '';
    }
  }

  String _buildSourceContent(String sourceText, String? transcript) {
    final String text = sourceText.trim();
    if (text.isNotEmpty) return text;
    return (transcript ?? '').trim();
  }

  String _buildPrompt({
    required String title,
    required StudyMaterialType type,
    required List<StudyOutputType> outputs,
    required String content,
  }) {
    final List<String> requested = outputs
        .map((StudyOutputType output) => '- ${output.name}: ${output.description}')
        .toList();
    final String materialLabel = type == StudyMaterialType.audio
        ? 'audio de clase'
        : 'documento de clase';
    return '''
Analiza el siguiente $materialLabel llamado "$title" y genera solo las salidas solicitadas.

Salidas solicitadas:
${requested.join('\n')}

Devuelve un objeto JSON con esta estructura exacta, usando cadenas vacías o listas vacías cuando una salida no se haya solicitado:
{
  "summary": "texto resumido con puntos clave",
  "keyPoints": ["idea 1", "idea 2"],
  "transcript": "transcripción completa y limpia",
  "mindMap": {
    "title": "tema central",
    "children": [
      {"title": "rama", "children": [{"title": "subrama", "children": []}]}
    ]
  },
  "flashcards": [
    {"question": "pregunta", "answer": "respuesta"}
  ]
}

Reglas:
- Usa el nombre exacto de materias, personas y conceptos que aparezcan en el contenido.
- No inventes datos que no estén en el texto.
- Mantén las flashcards entre 5 y 12 pares si hay suficiente contenido.
- El mapa mental debe tener al menos 3 ramas principales.
- Escribe en español.

Contenido:
$content
''';
  }

  Map<String, dynamic> _decodeJson(String raw) {
    String cleaned = raw.trim();
    if (cleaned.startsWith('```')) {
      cleaned = cleaned.replaceFirst(RegExp(r'^```(?:json)?\s*'), '');
      cleaned = cleaned.replaceFirst(RegExp(r'\s*```$'), '');
    }
    final int start = cleaned.indexOf('{');
    final int end = cleaned.lastIndexOf('}');
    if (start >= 0 && end > start) {
      cleaned = cleaned.substring(start, end + 1);
    }
    final dynamic decoded = jsonDecode(cleaned);
    if (decoded is! Map) {
      throw const FormatException('La IA no devolvió un objeto JSON.');
    }
    return Map<String, dynamic>.from(decoded);
  }

  StudyMaterial _materialFromJson({
    required Map<String, dynamic> data,
    required String title,
    required StudyMaterialType type,
    required String fileName,
    required String sourceText,
    required List<StudyOutputType> outputs,
  }) {
    final List<dynamic> rawPoints = _asList(data['keyPoints']);
    final List<dynamic> rawCards = _asList(data['flashcards']);
    final Map<String, dynamic>? rawMindMap = data['mindMap'] is Map
        ? Map<String, dynamic>.from(data['mindMap'] as Map<dynamic, dynamic>)
        : null;
    final List<Flashcard> flashcards = rawCards
        .whereType<Map<dynamic, dynamic>>()
        .map((Map<dynamic, dynamic> card) => Flashcard(
              question: _asString(card['question']).trim(),
              answer: _asString(card['answer']).trim(),
            ))
        .where(
          (Flashcard card) =>
              card.question.isNotEmpty && card.answer.isNotEmpty,
        )
        .toList();
    return StudyMaterial(
      id: _uuid.v4(),
      title: title.trim().isEmpty ? 'Material de estudio' : title.trim(),
      type: type,
      fileName: fileName,
      summary: _asString(data['summary']).trim(),
      keyPoints: rawPoints
          .map((dynamic point) => _asString(point).trim())
          .where((String point) => point.isNotEmpty)
          .toList(),
      mindMap: rawMindMap == null
          ? const MindMapNode(title: 'Estudio')
          : MindMapNode.fromJson(rawMindMap),
      flashcards: flashcards,
      transcript: _asString(data['transcript']).trim(),
      createdAt: DateTime.now(),
      outputs: outputs,
      sourceText: sourceText,
    );
  }

  List<dynamic> _asList(dynamic value) {
    if (value is List) return value;
    if (value is String && value.trim().isNotEmpty) {
      return value
          .split(RegExp(r'[\r\n]+'))
          .map((String line) => line.replaceAll(RegExp(r'^[-*]\s*'), '').trim())
          .where((String line) => line.isNotEmpty)
          .toList();
    }
    return const <dynamic>[];
  }

  String _asString(dynamic value) {
    if (value == null) return '';
    if (value is String) return value;
    return '$value';
  }
}
