import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../core/utils/frame_safe_notifier.dart';
import '../../data/models/app_user.dart';
import '../../services/storage_service.dart';

class AuthController extends ChangeNotifier with FrameSafeNotifier {
  AuthController();

  final Uuid _uuid = const Uuid();

  StorageService? _storage;
  AppUser? _user;
  bool _isLoading = true;
  bool _disposed = false;

  AppUser? get user => _user;

  bool get isLoading => _isLoading;

  bool get isSignedIn => _user != null;

  String get displayName => _user?.displayName ?? 'Invitado';

  String? get groupCode => _user?.groupCode;

  bool get groupMode => _user?.groupMode ?? false;

  Future<void> initialize() async {
    try {
      _storage = await StorageService.create();
      _user = _storage!.loadUser();
      StorageService.setActiveAccount(_user?.id);
      if (_user != null) {
        final Map<String, AppUser> accounts = _storage!.loadAccounts();
        if (accounts.isEmpty) {
          await _storage!.migrateLegacyDataIfNeeded();
        }
        if (!accounts.values.any(
          (AppUser account) => account.id == _user!.id,
        )) {
          accounts[_accountKey(
            name: _user!.name,
            email: _user!.email,
          )] = _user!;
          await _storage!.saveAccounts(accounts);
        }
      }
    } catch (error) {
      debugPrint('No se pudo cargar el usuario: $error');
    } finally {
      _isLoading = false;
      _notifySafe();
    }
  }

  Future<void> signIn({required String name, required String email}) async {
    final String trimmedName = name.trim();
    final String trimmedEmail = email.trim();
    final StorageService? storage = _storage;
    final Map<String, AppUser> accounts =
        storage?.loadAccounts() ?? <String, AppUser>{};
    final bool firstAccount = accounts.isEmpty;
    final String key = _accountKey(name: trimmedName, email: trimmedEmail);
    final AppUser? existing =
        accounts[key] ?? _findAccountByName(accounts, trimmedName);
    _user = AppUser(
      id: existing?.id.isNotEmpty == true ? existing!.id : _uuid.v4(),
      name: trimmedName,
      email: trimmedEmail,
      groupCode: existing?.groupCode,
      groupMode: existing?.groupMode ?? false,
    );
    StorageService.setActiveAccount(_user!.id);
    if (firstAccount) {
      await storage?.migrateLegacyDataIfNeeded();
    }
    accounts[_accountKey(name: _user!.name, email: _user!.email)] = _user!;
    await storage?.saveAccounts(accounts);
    await storage?.saveUser(_user);
    _notifySafe();
  }

  Future<void> updateProfile({required String name, required String email}) async {
    final AppUser? current = _user;
    if (current == null) return;
    final StorageService? storage = _storage;
    final Map<String, AppUser> accounts =
        storage?.loadAccounts() ?? <String, AppUser>{};
    accounts.removeWhere((String key, AppUser user) => user.id == current.id);
    _user = current.copyWith(name: name.trim(), email: email.trim());
    accounts[_accountKey(name: _user!.name, email: _user!.email)] = _user!;
    await storage?.saveAccounts(accounts);
    await storage?.saveUser(_user);
    _notifySafe();
  }

  Future<void> signOut() async {
    _user = null;
    StorageService.setActiveAccount(null);
    await _storage?.saveUser(null);
    _notifySafe();
  }

  String _accountKey({required String name, required String email}) {
    final String normalizedEmail = email.trim().toLowerCase();
    if (normalizedEmail.isNotEmpty) return 'email:$normalizedEmail';
    return 'name:${name.trim().toLowerCase()}';
  }

  AppUser? _findAccountByName(Map<String, AppUser> accounts, String name) {
    final String normalized = name.trim().toLowerCase();
    if (normalized.isEmpty) return null;
    for (final AppUser user in accounts.values) {
      if (user.name.trim().toLowerCase() == normalized) return user;
    }
    return null;
  }

  Future<void> setGroupMode(bool enabled) async {
    final AppUser? current = _user;
    if (current == null) return;
    final String? code = enabled
        ? (current.groupCode == null || current.groupCode!.isEmpty
              ? _generateGroupCode()
              : current.groupCode)
        : current.groupCode;
    _user = current.copyWith(groupCode: code, groupMode: enabled);
    await _persistCurrentUser();
    _notifySafe();
  }

  Future<void> joinGroup(String code) async {
    final AppUser? current = _user;
    if (current == null) return;
    final String normalized = normalizeGroupCode(code);
    if (normalized.isEmpty) return;
    _user = current.copyWith(groupCode: normalized, groupMode: true);
    await _persistCurrentUser();
    _notifySafe();
  }

  Future<void> leaveGroup() async {
    final AppUser? current = _user;
    if (current == null) return;
    _user = current.copyWith(clearGroupCode: true, groupMode: false);
    await _persistCurrentUser();
    _notifySafe();
  }

  Future<void> _persistCurrentUser() async {
    final AppUser? user = _user;
    final StorageService? storage = _storage;
    if (user == null || storage == null) return;
    await storage.saveUser(user);
    final Map<String, AppUser> accounts = storage.loadAccounts();
    accounts.removeWhere(
      (String key, AppUser account) => account.id == user.id,
    );
    accounts[_accountKey(name: user.name, email: user.email)] = user;
    await storage.saveAccounts(accounts);
  }

  void _notifySafe() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  String generateGroupCode() => _generateGroupCode();

  String normalizeGroupCode(String value) =>
      value.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  String _generateGroupCode() {
    const String alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final String raw = _uuid.v4().replaceAll('-', '').toUpperCase();
    final StringBuffer buffer = StringBuffer();
    for (int index = 0; index < 6; index++) {
      final int code = raw.codeUnitAt(index) % alphabet.length;
      buffer.write(alphabet[code]);
    }
    return buffer.toString();
  }
}
