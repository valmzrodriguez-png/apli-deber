import 'package:flutter/foundation.dart';

import '../../core/utils/frame_safe_notifier.dart';
import '../../data/models/app_user.dart';
import '../../data/models/study_material.dart';
import '../../services/ai_study_service.dart';
import '../../services/storage_service.dart';
import '../../services/study_content_service.dart';

class StudyController extends ChangeNotifier with FrameSafeNotifier {
  StudyController({
    StudyContentService? contentService,
    AiStudyService? aiService,
  }) : _contentService = contentService ?? StudyContentService(),
       _aiService = aiService ?? AiStudyService();

  final StudyContentService _contentService;
  final AiStudyService _aiService;

  bool get isAiConfigured => _aiService.isConfigured;

  StorageService? _storage;
  List<StudyMaterial> _materials = <StudyMaterial>[];
  bool _isLoading = true;

  List<StudyMaterial> get materials =>
      List<StudyMaterial>.unmodifiable(_materials);

  bool get isLoading => _isLoading;

  Future<void> initialize() async {
    try {
      _storage = await StorageService.create();
      _materials = _storage!.loadStudyMaterials()
        ..sort(
          (StudyMaterial a, StudyMaterial b) =>
              b.createdAt.compareTo(a.createdAt),
        );
    } catch (error) {
      debugPrint('No se pudo cargar el material de estudio: $error');
    } finally {
      _isLoading = false;
      _notifySafe();
    }
  }

  Future<void> setSession(AppUser? user) async {
    StorageService.setActiveAccount(user?.id);
    try {
      _storage ??= await StorageService.create();
      _materials = _storage!.loadStudyMaterials()
        ..sort(
          (StudyMaterial a, StudyMaterial b) =>
              b.createdAt.compareTo(a.createdAt),
        );
    } catch (error) {
      debugPrint('No se pudo recargar el material de estudio: $error');
    } finally {
      _notifySafe();
    }
  }

  Future<StudyMaterial> addFromFile({
    required String path,
    required String fileName,
    required StudyMaterialType type,
    required String title,
    String? transcript,
    List<StudyOutputType> outputs = const <StudyOutputType>[
      StudyOutputType.transcript,
      StudyOutputType.mindMap,
      StudyOutputType.flashcards,
      StudyOutputType.summary,
    ],
  }) async {
    String text = '';
    String? resolvedTranscript = transcript;
    if (type == StudyMaterialType.document) {
      text = await _contentService.extractTextFromFile(path);
    } else if (_aiService.isConfigured && path.isNotEmpty) {
      final String transcribed = await _aiService.transcribeAudio(path);
      if (transcribed.isNotEmpty) resolvedTranscript = transcribed;
    }
    final StudyMaterial material = await _aiService.generate(
      title: title,
      type: type,
      fileName: fileName,
      sourceText: text,
      transcript: resolvedTranscript,
      outputs: outputs,
    );
    _materials = <StudyMaterial>[material, ..._materials];
    await _persist();
    _notifySafe();
    return material;
  }

  Future<StudyMaterial> addFromText({
    required String title,
    required StudyMaterialType type,
    required String text,
    String? transcript,
    List<StudyOutputType> outputs = const <StudyOutputType>[
      StudyOutputType.transcript,
      StudyOutputType.mindMap,
      StudyOutputType.flashcards,
      StudyOutputType.summary,
    ],
  }) async {
    final StudyMaterial material = await _aiService.generate(
      title: title,
      type: type,
      fileName: '',
      sourceText: text,
      transcript: transcript,
      outputs: outputs,
    );
    _materials = <StudyMaterial>[material, ..._materials];
    await _persist();
    _notifySafe();
    return material;
  }

  Future<StudyMaterial?> regenerate(
    String id,
    List<StudyOutputType> outputs,
  ) async {
    final StudyMaterial? current = byId(id);
    if (current == null) return null;
    final String text = current.sourceText.isNotEmpty
        ? current.sourceText
        : current.transcript;
    final StudyMaterial updated = await _aiService.generate(
      title: current.title,
      type: current.type,
      fileName: current.fileName,
      sourceText: text,
      transcript: current.transcript,
      outputs: outputs.isEmpty ? StudyOutputType.values : outputs,
    );
    final StudyMaterial merged = StudyMaterial(
      id: current.id,
      title: current.title,
      type: current.type,
      fileName: current.fileName,
      summary: updated.summary,
      keyPoints: updated.keyPoints,
      mindMap: updated.mindMap,
      flashcards: updated.flashcards,
      transcript: updated.transcript.isEmpty
          ? current.transcript
          : updated.transcript,
      createdAt: current.createdAt,
      showTranscript: current.showTranscript,
      outputs: outputs.isEmpty ? StudyOutputType.values : outputs,
      sourceText: updated.sourceText.isEmpty
          ? current.sourceText
          : updated.sourceText,
    );
    _materials = _materials
        .map((StudyMaterial material) => material.id == id ? merged : material)
        .toList();
    await _persist();
    _notifySafe();
    return merged;
  }

  Future<void> updateTranscript(String id, String transcript) async {
    _materials = _materials.map((StudyMaterial material) {
      if (material.id != id) return material;
      return material.copyWith(
        transcript: transcript,
        showTranscript: true,
      );
    }).toList();
    await _persist();
    _notifySafe();
  }

  Future<void> toggleTranscript(String id, {bool? show}) async {
    _materials = _materials.map((StudyMaterial material) {
      if (material.id != id) return material;
      return material.copyWith(showTranscript: show ?? !material.showTranscript);
    }).toList();
    await _persist();
    _notifySafe();
  }

  Future<void> delete(String id) async {
    _materials = _materials
        .where((StudyMaterial material) => material.id != id)
        .toList();
    await _persist();
    _notifySafe();
  }

  StudyMaterial? byId(String id) {
    for (final StudyMaterial material in _materials) {
      if (material.id == id) return material;
    }
    return null;
  }

  Future<void> _persist() async {
    await _storage?.saveStudyMaterials(_materials);
  }

  void _notifySafe() => notifyListeners();
}
