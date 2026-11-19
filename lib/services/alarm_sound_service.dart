import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

class AlarmSoundService {
  const AlarmSoundService();

  static const Set<String> supportedExtensions = <String>{
    'mp3',
    'wav',
    'm4a',
    'aac',
    'ogg',
    'opus',
  };

  Future<String?> importSound(String sourcePath, {String? fileName}) async {
    final String extension = _extensionOf(fileName ?? sourcePath);
    if (!supportedExtensions.contains(extension)) {
      throw const FormatException(
        'Formato no compatible. Usa MP3, WAV, M4A, AAC, OGG u OPUS.',
      );
    }
    try {
      final Directory support = await getApplicationSupportDirectory();
      final Directory folder = Directory('${support.path}/alarm_tones');
      if (!await folder.exists()) {
        await folder.create(recursive: true);
      }
      final String safeName =
          'tono_${DateTime.now().millisecondsSinceEpoch}.$extension';
      final File destination = File('${folder.path}/$safeName');
      await File(sourcePath).copy(destination.path);
      return destination.path;
    } catch (error) {
      debugPrint('No se pudo importar el tono de alarma: $error');
      return null;
    }
  }

  Future<void> deleteSound(String path) async {
    if (path.trim().isEmpty) return;
    try {
      final File file = File(path);
      if (await file.exists()) await file.delete();
    } catch (error) {
      debugPrint('No se pudo borrar el tono anterior: $error');
    }
  }

  String _extensionOf(String path) {
    final int dot = path.lastIndexOf('.');
    if (dot < 0 || dot == path.length - 1) return '';
    return path.substring(dot + 1).toLowerCase();
  }
}
