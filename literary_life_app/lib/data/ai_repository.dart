import 'dart:typed_data';

import '../core/api/api_client.dart';
import '../models/records.dart';
import '../models/work.dart';

class AiRepository {
  const AiRepository(this._api);

  final ApiClient _api;

  /// 後端等候模型最多 60 秒並可能重試一次，App 的逾時必須更長。
  static const _timeout = Duration(seconds: 150);

  static const maxContextLength = 12000;

  Future<List<String>> suggestTitles(WorkDraft draft) async {
    final data = await _help('title', draft);
    return (data['suggestions'] as List).cast<String>();
  }

  Future<String> polish(WorkDraft draft) async =>
      (await _help('polish', draft))['result'] as String;

  Future<Json> _help(String type, WorkDraft draft) => _api.post(
    '/ai/help',
    timeout: _timeout,
    body: {
      'help_type': type,
      'context': draft.content,
      'work_type': draft.type.name,
      'genre': draft.genre,
    },
  );

  Future<({String title, String content})> draftFrom(
    List<Inspiration> inspirations,
    WorkDraft draft,
  ) async {
    final data = await _api.post(
      '/ai/generate-draft',
      timeout: _timeout,
      body: {
        'work_type': draft.type.name,
        'genre': draft.genre,
        'inspirations': [
          for (final item in inspirations)
            {
              'event_time': item.eventTime.toIso8601String(),
              'location': item.location,
              'object_or_event': item.objectOrEvent,
              'detail_text': item.detailText,
              'feeling': item.feeling,
              'keywords': item.keywords,
            },
        ],
      },
    );
    return (title: data['title'] as String, content: data['content'] as String);
  }

  Future<CycleAnalysis> analyzeCycle(int cycleId) async => CycleAnalysis.fromJson(
    await _api.post('/ai/analyze', timeout: _timeout, body: {'cycle_id': cycleId}),
  );

  Future<({String title, String transcript})> transcribe(Uint8List audio, String filename) async {
    final data = await _api.upload(
      '/ai/transcribe-inspiration',
      field: 'audio',
      filename: filename,
      bytes: audio,
    );
    return (title: data['title'] as String, transcript: data['transcript'] as String);
  }
}
