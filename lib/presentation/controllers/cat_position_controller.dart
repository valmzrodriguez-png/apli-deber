import 'package:flutter/foundation.dart';

import '../../data/models/app_user.dart';
import '../../data/models/cat_position.dart';
import '../../services/storage_service.dart';

class CatPositionController extends ChangeNotifier {
  StorageService? _storage;
  CatPosition _position = const CatPosition();

  CatPosition get position => _position;

  Future<void> initialize() async {
    try {
      _storage ??= await StorageService.create();
      _position = _storage!.loadCatPosition();
    } catch (error) {
      _position = const CatPosition();
      debugPrint('No se pudo cargar la posición del gato: $error');
    }
    notifyListeners();
  }

  Future<void> setSession(AppUser? user) async {
    StorageService.setActiveAccount(user?.id);
    await initialize();
  }

  void move(CatPosition position) {
    final CatPosition next = position.clamped;
    if (next.x == _position.x && next.y == _position.y) return;
    _position = next;
    notifyListeners();
  }

  Future<void> persist() async {
    try {
      await _storage?.saveCatPosition(_position);
    } catch (error) {
      debugPrint('No se pudo guardar la posición del gato: $error');
    }
  }

  Future<void> setPosition(CatPosition position) async {
    move(position);
    await persist();
  }
}
