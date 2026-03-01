import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/comic.dart';

class StorageService {
  static const String _comicsKey = 'comics_list';
  static const String _themeKey = 'theme_mode';

  static Future<void> saveComics(List<Comic> comics) async {
    final prefs = await SharedPreferences.getInstance();
    final String encoded = jsonEncode(comics.map((c) => c.toJson()).toList());
    await prefs.setString(_comicsKey, encoded);
  }

  static Future<List<Comic>> loadComics() async {
    final prefs = await SharedPreferences.getInstance();
    final String? encoded = prefs.getString(_comicsKey);
    if (encoded == null) return [];

    final List<dynamic> decoded = jsonDecode(encoded);
    return decoded.map((item) => Comic.fromJson(item)).toList();
  }

  static Future<void> saveThemeMode(bool isDarkMode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_themeKey, isDarkMode);
  }

  static Future<bool?> loadThemeMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_themeKey);
  }
}
