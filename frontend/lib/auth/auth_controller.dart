import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../api/api_client.dart';
import '../models/models.dart';

/// Where the login token is kept. On Android it is encrypted with the Keystore.
abstract class TokenStore {
  Future<String?> read();
  Future<void> write(String token);
  Future<void> clear();
}

class SecureTokenStore implements TokenStore {
  static const _key = 'anecnotes_token';
  final _storage = const FlutterSecureStorage();

  @override
  Future<String?> read() => _storage.read(key: _key);
  @override
  Future<void> write(String token) => _storage.write(key: _key, value: token);
  @override
  Future<void> clear() => _storage.delete(key: _key);
}

/// [needsConnection]: signed in, but offline for longer than the server allows (`offline_days`); nothing is deleted,
/// the app asks to connect.
enum AuthStatus { unknown, signedOut, signedIn, needsConnection }

/// Holds the signed-in user and token; screens listen to it.
class AuthController extends ChangeNotifier {
  AuthController(this.api, this._store) {
    // Token expired or revoked: sign out, but keep unsent records for when the same teacher signs in again.
    api.onUnauthenticated = () => _signOutLocally(keepUnsent: true);
  }

  final ApiClient api;
  final TokenStore _store;

  AuthStatus status = AuthStatus.unknown;
  User? user;

  /// True when the session came from the phone's storage (then the app asks for the phone's screen lock).
  bool restoredFromStorage = false;

  /// Days the phone may stay signed in offline, from the server (default 7).
  int offlineDays = 7;

  /// Restores a saved session at app start.
  Future<void> restore() async {
    String? token;
    try {
      token = await _store.read();
    } catch (e) {
      // Unreadable storage (e.g. Keystore reset): fall back to the sign-in screen.
      debugPrint('Could not read the saved session: $e');
      await _store.clear().catchError((_) {});
    }
    if (token == null) {
      status = AuthStatus.signedOut;
      notifyListeners();
      return;
    }
    api.token = token;
    try {
      final me = await api.get('/auth/me');
      user = User.fromJson(me);
      offlineDays = (me['offline_days'] as int?) ?? offlineDays;
      restoredFromStorage = true;
      if (api.online.value) await api.offline?.signedInAs(user!.id);
      status = _withinOfflineLimit(me) ? AuthStatus.signedIn : AuthStatus.needsConnection;
    } on ApiException catch (e) {
      final saved = e.isNetworkError ? api.offline?.cached('/auth/me') : null;
      if (saved != null) {
        // Offline on Android: keep working with the profile saved at the last sign-in.
        user = User.fromJson(saved);
        offlineDays = (saved['offline_days'] as int?) ?? offlineDays;
        restoredFromStorage = true;
        status = _withinOfflineLimit(saved) ? AuthStatus.signedIn : AuthStatus.needsConnection;
        notifyListeners();
        return;
      }
      if (e.isNetworkError) {
        api.token = null;
      } else {
        await _store.clear();
        api.token = null;
      }
      status = AuthStatus.signedOut;
    }
    notifyListeners();
  }

  /// Online, always; offline, while the last answer from the server is newer than `offline_days`.
  bool _withinOfflineLimit(Map<String, dynamic> me) {
    if (api.online.value || api.offline == null) return true;
    final last = api.offline!.lastContact;
    return last != null && DateTime.now().difference(last) <= Duration(days: offlineDays);
  }

  /// Throws [ApiException] with a message suitable for display.
  Future<void> signIn(String email, String password) async {
    final j = await api.post('/auth/login', {
      'email': email.trim().toLowerCase(),
      'password': password,
      'device_name': kIsWeb ? 'Web browser' : 'Android app',
    });
    final token = j['token'] as String;
    api.token = token;
    await _store.write(token);
    final me = await api.get('/auth/me');
    user = User.fromJson(me);
    offlineDays = (me['offline_days'] as int?) ?? offlineDays;
    restoredFromStorage = false;
    await api.offline?.signedInAs(user!.id);
    status = AuthStatus.signedIn;
    notifyListeners();
  }

  Future<void> signOut() async {
    try {
      await api.post('/auth/logout');
    } on ApiException {
      // Sign out locally even if the server cannot be reached.
    }
    await _signOutLocally();
  }

  Future<void> _signOutLocally({bool keepUnsent = false}) async {
    api.token = null;
    user = null;
    await _store.clear();
    // Cached records and unsent items belong to this teacher. A forced sign-out keeps the unsent ones.
    if (keepUnsent) {
      await api.offline?.clearCache();
    } else {
      await api.offline?.clearData();
    }
    status = AuthStatus.signedOut;
    notifyListeners();
  }
}
