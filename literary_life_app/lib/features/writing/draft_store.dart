import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../models/work.dart';

class StoredDraft {
  const StoredDraft(this.draft, this.savedAt);

  final WorkDraft draft;
  final DateTime savedAt;
}

/// 尚未送出的文字存在本機，App 被關閉、斷線或登入逾時都不會遺失。
///
/// 每篇作品各有一份，另有一份給還沒建立的新作品；不同帳號互不相見。
class DraftStore {
  const DraftStore(this._preferences, {required this.userId});

  final SharedPreferences _preferences;
  final int userId;

  String _key(int? workId) => 'draft:$userId:${workId ?? 'new'}';

  StoredDraft? read(int? workId) {
    final raw = _preferences.getString(_key(workId));
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return StoredDraft(
        WorkDraft.fromJson(json['draft'] as Map<String, dynamic>),
        DateTime.parse(json['saved_at'] as String).toLocal(),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> write(int? workId, WorkDraft draft, {DateTime? now}) => _preferences.setString(
    _key(workId),
    jsonEncode({
      // toJson 會去除標題頭尾空白；暫存要保留使用者正在輸入的樣子。
      'draft': {...draft.toJson(), 'title': draft.title},
      'saved_at': (now ?? DateTime.now()).toUtc().toIso8601String(),
    }),
  );

  Future<void> clear(int? workId) => _preferences.remove(_key(workId));
}
