import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/storage_keys.dart';

/// Akses ke cache draft form (autosave). Hanya data layer yang boleh
/// menyentuh SharedPreferences & jsonDecode.
class PredictionDraftDatasource {
  PredictionDraftDatasource({this.accountScope});
  final String? accountScope;
  String? get _keyDraft => accountStorageKey('rp_draft', accountScope);

  /// Baca draft mentah sebagai map (null bila belum ada / korup).
  Future<Map<String, dynamic>?> loadDraft() async {
    final key = _keyDraft;
    if (key == null) return null;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key);
    if (raw == null) return null;
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return null; // draft korup → abaikan
    }
  }

  Future<void> saveDraft(Map<String, dynamic> draft) async {
    final key = _keyDraft;
    if (key == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, jsonEncode(draft));
  }
}
