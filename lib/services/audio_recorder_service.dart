import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

class AudioRecorderService {
  AudioRecorderService();

  final AudioRecorder _recorder = AudioRecorder();
  String? _currentPath;

  bool get isRecording => _currentPath != null;

  String? get currentPath => _currentPath;

  Future<bool> hasPermission() async {
    try {
      return await _recorder.hasPermission();
    } catch (_) {
      return false;
    }
  }

  Future<String?> start() async {
    if (!await hasPermission()) return null;
    final Directory directory = await getTemporaryDirectory();
    final String path =
        '${directory.path}/aplideber_clase_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.aacLc,
        bitRate: 128000,
        sampleRate: 44100,
      ),
      path: path,
    );
    _currentPath = path;
    return path;
  }

  Future<String?> stop() async {
    if (_currentPath == null) return null;
    try {
      final String? result = await _recorder.stop();
      _currentPath = null;
      return result;
    } catch (_) {
      _currentPath = null;
      return null;
    }
  }

  Future<void> cancel() async {
    if (_currentPath == null) return;
    try {
      await _recorder.cancel();
    } catch (_) {
      // Si el complemento no soporta cancelar, se descarta la ruta.
    }
    _currentPath = null;
  }

  Future<void> dispose() async {
    try {
      await _recorder.dispose();
    } catch (_) {
      // La grabadora puede ya estar liberada por el sistema.
    }
  }
}
