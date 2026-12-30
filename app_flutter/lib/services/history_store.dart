import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/risk_models.dart';

/// Görüşme sonuçlarının cihazda saklandığı basit geçmiş deposu.
/// Yalnızca skor ve zaman bilgisi tutulur — ses kaydı saklanmaz.
class HistoryStore {
  static const _key = 'call_history_v1';
  static const _limit = 50;

  Future<List<CallRecord>> load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getStringList(_key) ?? const <String>[];
    return raw
        .map((e) {
          try {
            return CallRecord.fromJson(jsonDecode(e) as Map<String, dynamic>);
          } catch (_) {
            return null;
          }
        })
        .whereType<CallRecord>()
        .toList();
  }

  Future<void> add(CallRecord record) async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getStringList(_key) ?? <String>[];
    raw.insert(0, jsonEncode(record.toJson()));
    if (raw.length > _limit) raw.removeRange(_limit, raw.length);
    await p.setStringList(_key, raw);
  }

  Future<void> clear() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_key);
  }
}
