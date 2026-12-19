import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// Anonymous player identity, created once per install/browser.
Future<String> loadOrCreatePlayerId() async {
  final prefs = await SharedPreferences.getInstance();
  var id = prefs.getString('player_id');
  if (id == null) {
    id = const Uuid().v4();
    await prefs.setString('player_id', id);
  }
  return id;
}
