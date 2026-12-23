import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// Who is using the app on this device.
/// Every device has a guest id, used before anyone logs in. Logging in adds an account token,
/// and the server then uses the account's data for every request.
class Session {
  Session._(this._prefs);

  static Session? _current;
  static Session get current => _current!;

  final SharedPreferences _prefs;

  static const _guestKey = 'player_id'; // same key as earlier versions, so guest progress carries over
  static const _tokenKey = 'auth_token';
  static const _emailKey = 'auth_email';
  static const _nameKey = 'auth_name';
  static const _expiredKey = 'auth_expired';
  static const _onboardingKey = 'onboarding_done';

  /// Call once at startup, before the app is shown.
  static Future<Session> load() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(_guestKey) == null) {
      await prefs.setString(_guestKey, const Uuid().v4());
    } else if (prefs.getBool(_onboardingKey) == null) {
      // Installed before the welcome screen existed: they already know the app, so skip it.
      await prefs.setBool(_onboardingKey, true);
    }
    final session = Session._(prefs);
    _current = session;
    return session;
  }

  String get guestId => _prefs.getString(_guestKey)!;
  String? get token => _prefs.getString(_tokenKey);
  String? get email => _prefs.getString(_emailKey);
  String get name => _prefs.getString(_nameKey) ?? '';
  bool get isLoggedIn => token != null;
  bool get sessionExpired => _prefs.getBool(_expiredKey) ?? false;

  /// True once the player has chosen between an account and guest mode.
  bool get onboardingDone => _prefs.getBool(_onboardingKey) ?? false;

  Future<void> setOnboardingDone() => _prefs.setBool(_onboardingKey, true);

  /// Shown name: the player's name, else the part of their email before the @.
  String get displayName {
    if (name.isNotEmpty) return name;
    final e = email ?? '';
    final at = e.indexOf('@');
    return at > 0 ? e.substring(0, at) : 'Solver';
  }

  Future<void> saveAccount({required String token, required String email, required String name}) async {
    await _prefs.setString(_tokenKey, token);
    await _prefs.setString(_emailKey, email);
    await _prefs.setString(_nameKey, name);
    await _prefs.remove(_expiredKey);
  }

  /// The server rejected the login (expired or invalid). Keep playing as a guest, and say so.
  Future<void> markExpired() async {
    await _prefs.remove(_tokenKey);
    await _prefs.remove(_emailKey);
    await _prefs.remove(_nameKey);
    await _prefs.setBool(_expiredKey, true);
  }

  /// Logs out and starts a fresh guest identity, so the next person never sees the account.
  Future<void> logout() async {
    await _prefs.remove(_tokenKey);
    await _prefs.remove(_emailKey);
    await _prefs.remove(_nameKey);
    await _prefs.remove(_expiredKey);
    await _prefs.setString(_guestKey, const Uuid().v4());
    // Logging out returns to the welcome screen, so the player chooses again.
    await _prefs.setBool(_onboardingKey, false);
  }

  Future<void> dismissExpiredNotice() => _prefs.remove(_expiredKey);

  /// Keeps the name shown on the home screen in step after it is changed on the profile.
  Future<void> setName(String newName) => _prefs.setString(_nameKey, newName);
}
