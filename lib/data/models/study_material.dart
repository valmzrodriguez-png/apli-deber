enum StudyMaterialType { document, audio }

extension StudyMaterialTypeLabel on StudyMaterialType {
  String get label => this == StudyMaterialType.audio ? 'Audio' : 'Documento';

  static StudyMaterialType fromName(String? name) {
    return StudyMaterialType.values.firstWhere(
      (StudyMaterialType type) => type.name == name,
      orElse: () => StudyMaterialType.document,
    );
  }
}

/// Salidas que el usuario puede generar para un material de estudio.
enum StudyOutputType { transcript, mindMap, flashcards, summary }

extension StudyOutputTypeInfo on StudyOutputType {
  String get label {
    switch (this) {
      case StudyOutputType.transcript:
        return 'Transcripción';
      case StudyOutputType.mindMap:
        return 'Mapa mental';
      case StudyOutputType.flashcards:
        return 'Flashcards';
      case StudyOutputType.summary:
        return 'Texto resumido';
    }
  }

  String get description {
    switch (this) {
      case StudyOutputType.transcript:
        return 'Texto completo de la clase con vista visual o de lectura.';
      case StudyOutputType.mindMap:
        return 'Ideas organizadas en jerarquía, compatible con Mermaid.';
      case StudyOutputType.flashcards:
        return 'Pares de pregunta y respuesta para memorizar.';
      case StudyOutputType.summary:
        return 'Puntos clave y apuntes limpios para repasar.';
    }
  }

  static StudyOutputType fromName(String? name) {
    return StudyOutputType.values.firstWhere(
      (StudyOutputType type) => type.name == name,
      orElse: () => StudyOutputType.summary,
    );
  }
}

class Flashcard {
  const Flashcard({required this.question, required this.answer});

  final String question;
  final String answer;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'question': question,
    'answer': answer,
  };

  factory Flashcard.fromJson(Map<String, dynamic> json) {
    return Flashcard(
      question: json['question'] as String? ?? 'Pregunta',
      answer: json['answer'] as String? ?? 'Respuesta',
    );
  }
}

class MindMapNode {
  const MindMapNode({required this.title, this.children = const <MindMapNode>[]});

  final String title;
  final List<MindMapNode> children;

  /// Representación jerárquica lista para copiar en Mermaid.
  String toMermaid({int depth = 0}) {
    final StringBuffer buffer = StringBuffer();
    if (depth == 0) {
      buffer.writeln('mindmap');
      buffer.writeln('  root(("${_safeLabel()}"))');
    }
    for (final MindMapNode child in children) {
      buffer.write(child._mindMapLine(depth + 1));
    }
    return buffer.toString();
  }

  String _mindMapLine(int depth) {
    final StringBuffer buffer = StringBuffer();
    buffer.writeln('${'  ' * depth}${_safeLabel()}');
    for (final MindMapNode child in children) {
      buffer.write(child._mindMapLine(depth + 1));
    }
    return buffer.toString();
  }

  String _safeLabel() {
    final String clean = title
        .replaceAll(RegExp(r'[\r\n]+'), ' ')
        .replaceAll(RegExp(r'[\[\]{}()"`]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return clean.isEmpty ? 'Idea' : clean;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'title': title,
    'children': children.map((MindMapNode node) => node.toJson()).toList(),
  };

  factory MindMapNode.fromJson(Map<String, dynamic> json) {
    final List<dynamic> rawChildren =
        (json['children'] as List<dynamic>?) ?? const <dynamic>[];
    return MindMapNode(
      title: json['title'] as String? ?? 'Idea',
      children: rawChildren
          .map(
            (dynamic child) => MindMapNode.fromJson(
              Map<String, dynamic>.from(child as Map<dynamic, dynamic>),
            ),
          )
          .toList(),
    );
  }
}

class StudyMaterial {
  const StudyMaterial({
    required this.id,
    required this.title,
    required this.type,
    required this.fileName,
    required this.summary,
    required this.keyPoints,
    required this.mindMap,
    required this.flashcards,
    required this.transcript,
    required this.createdAt,
    this.showTranscript = false,
    this.outputs = const <StudyOutputType>[
      StudyOutputType.transcript,
      StudyOutputType.mindMap,
      StudyOutputType.flashcards,
      StudyOutputType.summary,
    ],
    this.sourceText = '',
  });

  final String id;
  final String title;
  final StudyMaterialType type;
  final String fileName;
  final String summary;
  final List<String> keyPoints;
  final MindMapNode mindMap;
  final List<Flashcard> flashcards;
  final String transcript;
  final DateTime createdAt;
  final bool showTranscript;
  final List<StudyOutputType> outputs;
  final String sourceText;

  bool hasOutput(StudyOutputType output) => outputs.contains(output);

  bool get isAiGenerated => sourceText.isNotEmpty;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'title': title,
      'type': type.name,
      'fileName': fileName,
      'summary': summary,
      'keyPoints': keyPoints,
      'mindMap': mindMap.toJson(),
      'flashcards': flashcards.map((Flashcard card) => card.toJson()).toList(),
      'transcript': transcript,
      'createdAt': createdAt.toIso8601String(),
      'showTranscript': showTranscript,
      'outputs': outputs.map((StudyOutputType output) => output.name).toList(),
      'sourceText': sourceText,
    };
  }

  factory StudyMaterial.fromJson(Map<String, dynamic> json) {
    final List<dynamic> rawPoints =
        (json['keyPoints'] as List<dynamic>?) ?? const <dynamic>[];
    final List<dynamic> rawCards =
        (json['flashcards'] as List<dynamic>?) ?? const <dynamic>[];
    final List<dynamic> rawOutputs =
        (json['outputs'] as List<dynamic>?) ?? const <dynamic>[];
    final Map<String, dynamic> rawMindMap = Map<String, dynamic>.from(
      (json['mindMap'] as Map<dynamic, dynamic>?) ?? const <dynamic, dynamic>{},
    );
    return StudyMaterial(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? 'Material de estudio',
      type: StudyMaterialTypeLabel.fromName(json['type'] as String?),
      fileName: json['fileName'] as String? ?? '',
      summary: json['summary'] as String? ?? '',
      keyPoints: rawPoints.map((dynamic point) => '$point').toList(),
      mindMap: rawMindMap.isEmpty
          ? const MindMapNode(title: 'Estudio')
          : MindMapNode.fromJson(rawMindMap),
      flashcards: rawCards
          .map(
            (dynamic card) => Flashcard.fromJson(
              Map<String, dynamic>.from(card as Map<dynamic, dynamic>),
            ),
          )
          .toList(),
      transcript: json['transcript'] as String? ?? '',
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      showTranscript: json['showTranscript'] as bool? ?? false,
      outputs: rawOutputs.isEmpty
          ? const <StudyOutputType>[
              StudyOutputType.transcript,
              StudyOutputType.mindMap,
              StudyOutputType.flashcards,
              StudyOutputType.summary,
            ]
          : rawOutputs
                .map((dynamic output) => StudyOutputTypeInfo.fromName('$output'))
                .toList(),
      sourceText: json['sourceText'] as String? ?? '',
    );
  }

  StudyMaterial copyWith({
    String? title,
    String? summary,
    List<String>? keyPoints,
    MindMapNode? mindMap,
    List<Flashcard>? flashcards,
    String? transcript,
    bool? showTranscript,
    List<StudyOutputType>? outputs,
    String? sourceText,
  }) {
    return StudyMaterial(
      id: id,
      title: title ?? this.title,
      type: type,
      fileName: fileName,
      summary: summary ?? this.summary,
      keyPoints: keyPoints ?? this.keyPoints,
      mindMap: mindMap ?? this.mindMap,
      flashcards: flashcards ?? this.flashcards,
      transcript: transcript ?? this.transcript,
      createdAt: createdAt,
      showTranscript: showTranscript ?? this.showTranscript,
      outputs: outputs ?? this.outputs,
      sourceText: sourceText ?? this.sourceText,
    );
  }
}
