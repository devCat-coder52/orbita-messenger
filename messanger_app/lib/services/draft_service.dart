import 'package:shared_preferences/shared_preferences.dart';

/// Черновики сообщений: недописанный текст хранится по собеседнику.
///
/// Ключ — id собеседника, а не чата: пока переписка только один-на-один,
/// это стабильнее (чат может ещё не существовать, пока не отправлено первое
/// сообщение), и черновик не потеряется при пересоздании чата.
class DraftService {
  static const String _prefix = 'draft:';

  static String _key(int peerId) => '$_prefix$peerId';

  static Future<String?> load(int peerId) async {
    final prefs = await SharedPreferences.getInstance();
    final text = prefs.getString(_key(peerId));
    if (text == null || text.trim().isEmpty) return null;
    return text;
  }

  static Future<void> save(int peerId, String text) async {
    final prefs = await SharedPreferences.getInstance();
    if (text.trim().isEmpty) {
      await prefs.remove(_key(peerId));
      return;
    }
    await prefs.setString(_key(peerId), text);
  }

  static Future<void> clear(int peerId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key(peerId));
  }
}
