import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'models.dart';

class WishlistManager {
  static const _key = 'tracked_skins';

  static Future<List<TrackedSkin>> getTrackedSkins() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list
        .map((e) => TrackedSkin.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<bool> isTracked(String name) async {
    final list = await getTrackedSkins();
    return list.any((e) => e.name.toLowerCase() == name.toLowerCase());
  }

  static Future<bool> toggleSkin(String name, String iconUrl) async {
    final prefs = await SharedPreferences.getInstance();
    final list = await getTrackedSkins();
    final idx =
    list.indexWhere((e) => e.name.toLowerCase() == name.toLowerCase());
    bool added;
    if (idx >= 0) {
      list.removeAt(idx);
      added = false;
    } else {
      list.add(TrackedSkin(name: name, iconUrl: iconUrl));
      added = true;
    }
    await prefs.setString(
      _key,
      jsonEncode(list.map((e) => e.toJson()).toList()),
    );
    return added;
  }

  static Future<void> removeSkin(String name) async {
    final prefs = await SharedPreferences.getInstance();
    final list = await getTrackedSkins();
    list.removeWhere((e) => e.name.toLowerCase() == name.toLowerCase());
    await prefs.setString(
      _key,
      jsonEncode(list.map((e) => e.toJson()).toList()),
    );
  }
}