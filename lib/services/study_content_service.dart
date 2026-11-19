import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:uuid/uuid.dart';

import '../data/models/study_material.dart';

class StudyContentService {
  StudyContentService();

  final Uuid _uuid = const Uuid();

  Future<String> extractTextFromFile(String path) async {
    final String extension = path.split('.').last.toLowerCase();
    if (extension == 'txt' || extension == 'md' || extension == 'csv') {
      try {
        return await File(path).readAsString();
      } catch (error) {
        debugPrint('No se pudo leer el archivo de texto: $error');
        return '';
      }
    }
    if (extension == 'pdf') {
      try {
        final List<int> bytes = await File(path).readAsBytes();
        final PdfDocument document = PdfDocument(inputBytes: bytes);
        try {
          return PdfTextExtractor(document).extractText();
        } finally {
          document.dispose();
        }
      } catch (error) {
        debugPrint('No se pudo extraer el texto del PDF: $error');
        return '';
      }
    }
    return '';
  }

  StudyMaterial generate({
    required String title,
    required StudyMaterialType type,
    required String fileName,
    required String sourceText,
    String? transcript,
    List<StudyOutputType> outputs = const <StudyOutputType>[
      StudyOutputType.transcript,
      StudyOutputType.mindMap,
      StudyOutputType.flashcards,
      StudyOutputType.summary,
    ],
  }) {
    final String cleanText = _normalize(sourceText);
    final String providedTranscript = _normalize(transcript ?? '');
    final String analysisText = cleanText.isNotEmpty
        ? cleanText
        : providedTranscript;
    final String audioTranscript = type == StudyMaterialType.audio
        ? _buildTranscript(
            title: title,
            fileName: fileName,
            text: analysisText,
            provided: providedTranscript,
          )
        : analysisText;
    final List<String> sentences = _splitSentences(analysisText);
    final List<String> keyPoints = _keyPoints(sentences);
    final List<String> keywords = _keywords(analysisText);
    final String summary = _buildSummary(
      title: title,
      type: type,
      sentences: sentences,
    );
    final List<Flashcard> flashcards = _buildFlashcards(
      title: title,
      sentences: sentences,
      keywords: keywords,
    );
    final MindMapNode mindMap = _buildMindMap(
      title: title,
      keyPoints: keyPoints,
      keywords: keywords,
      isAudio: type == StudyMaterialType.audio,
    );

    return StudyMaterial(
      id: _uuid.v4(),
      title: title.trim().isEmpty ? 'Material de estudio' : title.trim(),
      type: type,
      fileName: fileName,
      summary: summary,
      keyPoints: keyPoints,
      mindMap: mindMap,
      flashcards: flashcards,
      transcript: audioTranscript,
      createdAt: DateTime.now(),
      outputs: outputs,
      sourceText: analysisText,
    );
  }

  String _buildTranscript({
    required String title,
    required String fileName,
    required String text,
    String? provided,
  }) {
    final String manual = (provided ?? '').trim();
    if (manual.isNotEmpty) {
      return 'Transcripción de la clase «$title»\n\n$manual';
    }
    if (text.isNotEmpty) {
      return 'Transcripción de la clase «$title»\n\n$text';
    }
    return 'Transcripción de la clase «$title»\n\n'
        'Archivo: ${fileName.isEmpty ? 'audio de clase' : fileName}\n\n'
        'No se pudo transcribir automáticamente este audio. Para obtener la '
        'transcripción real configura APLIDEBER_AI_KEY al compilar o pega el '
        'texto de la clase en el material.';
  }

  String _buildSummary({
    required String title,
    required StudyMaterialType type,
    required List<String> sentences,
  }) {
    if (sentences.isEmpty) {
      return 'Este ${type == StudyMaterialType.audio ? 'audio' : 'documento'} '
          '«$title» está listo para estudiar. Agrega texto o la transcripción '
          'de la clase para enriquecer el resumen automático, el mapa mental y '
          'las tarjetas de memoria.';
    }
    final List<String> selected = sentences.take(4).toList();
    return 'Resumen de «$title»\n\n${selected.join(' ')}';
  }

  List<String> _keyPoints(List<String> sentences) {
    if (sentences.isEmpty) {
      return <String>[
        'Organiza las ideas principales del recurso.',
        'Relaciona los conceptos con tus materias.',
        'Repasa las tarjetas de memoria antes de la clase.',
      ];
    }
    final List<String> sorted = List<String>.from(sentences)
      ..sort((String a, String b) => b.length.compareTo(a.length));
    return sorted
        .take(5)
        .map((String sentence) => _shorten(sentence, 150))
        .toList();
  }

  List<String> _keywords(String text) {
    if (text.isEmpty) {
      return <String>['estudio', 'repaso', 'conceptos'];
    }
    const Set<String> stopWords = <String>{
      'para',
      'porque',
      'cuando',
      'donde',
      'desde',
      'hasta',
      'entre',
      'sobre',
      'también',
      'tambien',
      'puede',
      'pueden',
      'cómo',
      'como',
      'este',
      'esta',
      'estos',
      'estas',
      'that',
      'with',
      'from',
      'esto',
      'esos',
      'esas',
      'clase',
      'tema',
      'tarea',
      'según',
      'segun',
      'hacer',
      'tiene',
      'tienen',
      'forma',
      'parte',
      'cada',
      'todo',
      'toda',
      'todos',
      'todas',
    };
    final Map<String, int> counts = <String, int>{};
    final Iterable<RegExpMatch> matches = RegExp(
      r'[A-Za-zÁÉÍÓÚÜÑáéíóúüñ]{4,}',
    ).allMatches(text);
    for (final RegExpMatch match in matches) {
      final String word = (match.group(0) ?? '').toLowerCase();
      if (word.isEmpty || stopWords.contains(word)) continue;
      counts[word] = (counts[word] ?? 0) + 1;
    }
    final List<String> keywords = counts.keys.toList()
      ..sort((String a, String b) {
        final int byCount = (counts[b] ?? 0).compareTo(counts[a] ?? 0);
        if (byCount != 0) return byCount;
        return b.length.compareTo(a.length);
      });
    return keywords.take(6).map(_capitalize).toList();
  }

  List<Flashcard> _buildFlashcards({
    required String title,
    required List<String> sentences,
    required List<String> keywords,
  }) {
    final List<Flashcard> cards = <Flashcard>[];
    for (int index = 0; index < sentences.length && cards.length < 6; index++) {
      final String sentence = sentences[index];
      if (sentence.length < 25) continue;
      final String keyword = keywords.isEmpty
          ? _capitalize(title)
          : keywords[index % keywords.length];
      cards.add(
        Flashcard(
          question: '¿Qué se explica sobre $keyword?',
          answer: _shorten(sentence, 220),
        ),
      );
    }
    if (cards.length < 3) {
      cards.addAll(<Flashcard>[
        Flashcard(
          question: '¿Cuál es la idea central de «$title»?',
          answer: cards.isEmpty
              ? 'Identifica la idea principal del recurso y explícala con tus palabras.'
              : cards.first.answer,
        ),
        Flashcard(
          question: '¿Qué conceptos debo repasar?',
          answer: keywords.isEmpty
              ? 'Repasa los conceptos principales y sus definiciones.'
              : keywords.join(', '),
        ),
        const Flashcard(
          question: '¿Cómo aplico lo aprendido?',
          answer:
              'Relaciona el contenido con un ejemplo de tu materia y explícalo en voz alta.',
        ),
      ]);
    }
    return cards;
  }

  MindMapNode _buildMindMap({
    required String title,
    required List<String> keyPoints,
    required List<String> keywords,
    required bool isAudio,
  }) {
    final List<MindMapNode> ideaNodes = keyPoints
        .take(4)
        .map((String point) => MindMapNode(title: _shorten(point, 90)))
        .toList();
    return MindMapNode(
      title: title.trim().isEmpty ? 'Material de estudio' : title.trim(),
      children: <MindMapNode>[
        MindMapNode(
          title: 'Ideas principales',
          children: ideaNodes.isEmpty
              ? <MindMapNode>[
                  const MindMapNode(title: 'Idea central del recurso'),
                ]
              : ideaNodes,
        ),
        MindMapNode(
          title: 'Conceptos clave',
          children: keywords
              .map((String keyword) => MindMapNode(title: keyword))
              .toList(),
        ),
        MindMapNode(
          title: 'Para repasar',
          children: <MindMapNode>[
            MindMapNode(
              title: isAudio
                  ? 'Escucha la transcripción completa'
                  : 'Relee el resumen y las tarjetas',
            ),
            const MindMapNode(title: 'Explica el tema con tus palabras'),
            const MindMapNode(title: 'Crea un ejemplo propio'),
          ],
        ),
      ],
    );
  }

  static String _normalize(String text) =>
      text.replaceAll(RegExp(r'\s+'), ' ').trim();

  static List<String> _splitSentences(String text) {
    if (text.isEmpty) return <String>[];
    final Iterable<RegExpMatch> matches = RegExp(
      r'[^.!?]+[.!?]?',
    ).allMatches(text);
    return matches
        .map((RegExpMatch match) => match.group(0)?.trim() ?? '')
        .where((String sentence) => sentence.length > 12)
        .take(40)
        .toList();
  }

  static String _shorten(String value, int maxLength) {
    final String trimmed = value.trim();
    if (trimmed.length <= maxLength) return trimmed;
    return '${trimmed.substring(0, maxLength).trimRight()}…';
  }

  static String _capitalize(String value) {
    if (value.isEmpty) return value;
    return '${value[0].toUpperCase()}${value.substring(1)}';
  }
}
