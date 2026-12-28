import 'records.dart';

/// 作品分成「文學」與「生活」兩類，社群也依此分流。
enum WorkType {
  literary('文學'),
  life('生活');

  const WorkType(this.label);

  final String label;

  static WorkType parse(Object? value) => value == 'life' ? life : literary;
}

/// 文學作品的文體。生活類固定標示為「生活」。
const literaryGenres = ['散文', '新詩', '短札記', '微小說', '書信體'];
const lifeGenre = '生活';

class LiteraryWork {
  const LiteraryWork({
    required this.id,
    required this.userId,
    required this.title,
    required this.content,
    required this.createdAt,
    required this.updatedAt,
    this.type = WorkType.literary,
    this.genre = '散文',
    this.isPublished = false,
    this.hashtags = const [],
    this.authorNickname = '',
    this.sharedByNickname,
    this.responseCount = 0,
    this.isBookmarked = false,
    this.completedCycleId,
    this.completedCycleStart,
    this.completedCycleEnd,
    this.inspirationIds = const [],
  });

  factory LiteraryWork.fromJson(Map<String, dynamic> json) => LiteraryWork(
    id: json['id'] as int,
    userId: json['user_id'] as int,
    title: json['title'] as String,
    content: json['content'] as String,
    type: WorkType.parse(json['work_type']),
    genre: json['genre'] as String? ?? '散文',
    isPublished: json['is_published'] as bool? ?? false,
    hashtags: parseHashtags(json['hashtags'] as String? ?? ''),
    authorNickname: json['author_nickname'] as String? ?? '未命名',
    responseCount: json['response_count'] as int? ?? 0,
    isBookmarked: json['is_bookmarked'] as bool? ?? false,
    completedCycleId: json['completed_cycle_id'] as int?,
    completedCycleStart: parseOptionalDate(json['completed_cycle_start_date']),
    completedCycleEnd: parseOptionalDate(json['completed_cycle_end_date']),
    inspirationIds: (json['inspiration_ids'] as List?)?.cast<int>() ?? const [],
    createdAt: parseTime(json['created_at']),
    updatedAt: parseTime(json['updated_at']),
  );

  /// 社群動態的項目：時間是分享的時間，不是寫作的時間。
  factory LiteraryWork.fromFeed(Map<String, dynamic> json) {
    final sharedAt = parseTime(json['created_at']);
    final sharer = json['shared_by_nickname'] as String?;
    return LiteraryWork(
      id: json['work_id'] as int,
      userId: json['author_id'] as int,
      title: json['work_title'] as String,
      content: json['work_content'] as String,
      type: WorkType.parse(json['work_type']),
      genre: json['work_genre'] as String,
      isPublished: json['work_is_published'] as bool,
      hashtags: parseHashtags(json['work_hashtags'] as String? ?? ''),
      authorNickname: json['author_nickname'] as String,
      sharedByNickname: json['target_type'] == 'public' ? null : sharer,
      responseCount: json['response_count'] as int? ?? 0,
      isBookmarked: json['is_bookmarked'] as bool? ?? false,
      createdAt: sharedAt,
      updatedAt: sharedAt,
    );
  }

  final int id;
  final int userId;
  final String title;
  final String content;
  final WorkType type;
  final String genre;
  final bool isPublished;
  final List<String> hashtags;
  final String authorNickname;
  final String? sharedByNickname;
  final int responseCount;
  final bool isBookmarked;
  final int? completedCycleId;
  final DateTime? completedCycleStart;
  final DateTime? completedCycleEnd;
  final List<int> inspirationIds;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// 清單上的摘要：把換行收掉，行數才不會被空行佔滿。詩的分行改用「／」表示。
  String get excerpt {
    final lines = content.split('\n').map((line) => line.trim()).where((line) => line.isNotEmpty);
    return lines.join(genre == '新詩' ? '／' : ' ');
  }
}

List<String> parseHashtags(String raw) {
  final tags = <String>{};
  for (final token in raw.split(RegExp(r'[\s、,，]+'))) {
    final tag = token.replaceFirst(RegExp('^#+'), '');
    if (tag.isNotEmpty) tags.add(tag);
  }
  return tags.toList();
}

/// 送出或暫存的作品內容。
class WorkDraft {
  const WorkDraft({
    this.title = '',
    this.content = '',
    this.type = WorkType.literary,
    this.genre = '散文',
    this.hashtags = const [],
    this.completedCycleId,
    this.inspirationIds = const [],
  });

  factory WorkDraft.of(LiteraryWork work) => WorkDraft(
    title: work.title,
    content: work.content,
    type: work.type,
    genre: work.genre,
    hashtags: work.hashtags,
    completedCycleId: work.completedCycleId,
    inspirationIds: work.inspirationIds,
  );

  factory WorkDraft.fromJson(Map<String, dynamic> json) => WorkDraft(
    title: json['title'] as String? ?? '',
    content: json['content'] as String? ?? '',
    type: WorkType.parse(json['work_type']),
    genre: json['genre'] as String? ?? '散文',
    hashtags: parseHashtags(json['hashtags'] as String? ?? ''),
    completedCycleId: json['completed_cycle_id'] as int?,
    inspirationIds: (json['inspiration_ids'] as List?)?.cast<int>() ?? const [],
  );

  final String title;
  final String content;
  final WorkType type;
  final String genre;
  final List<String> hashtags;
  final int? completedCycleId;
  final List<int> inspirationIds;

  bool get isBlank => title.trim().isEmpty && content.trim().isEmpty;

  WorkDraft copyWith({
    String? title,
    String? content,
    WorkType? type,
    String? genre,
    List<String>? hashtags,
    int? Function()? completedCycleId,
    List<int>? inspirationIds,
  }) => WorkDraft(
    title: title ?? this.title,
    content: content ?? this.content,
    type: type ?? this.type,
    genre: genre ?? this.genre,
    hashtags: hashtags ?? this.hashtags,
    completedCycleId: completedCycleId == null ? this.completedCycleId : completedCycleId(),
    inspirationIds: inspirationIds ?? this.inspirationIds,
  );

  Map<String, dynamic> toJson() => {
    'title': title.trim(),
    'content': content,
    'work_type': type.name,
    'genre': genre,
    'hashtags': hashtags.map((tag) => '#$tag').join(' '),
    'completed_cycle_id': completedCycleId,
    'inspiration_ids': inspirationIds,
  };

  bool sameAs(WorkDraft other) => '${toJson()}' == '${other.toJson()}';
}

class WorkResponse {
  const WorkResponse({
    required this.id,
    required this.content,
    required this.authorNickname,
    required this.createdAt,
  });

  factory WorkResponse.fromJson(Map<String, dynamic> json) => WorkResponse(
    id: json['id'] as int,
    content: json['content'] as String,
    authorNickname: json['author_nickname'] as String? ?? '未命名',
    createdAt: parseTime(json['created_at']),
  );

  final int id;
  final String content;
  final String authorNickname;
  final DateTime createdAt;
}

class CycleAnalysis {
  const CycleAnalysis({
    required this.text,
    this.themes = const [],
    this.keywords = const [],
    this.emotions = const [],
    this.recommendedGenre = '',
    this.titles = const [],
    this.openings = const [],
  });

  factory CycleAnalysis.fromJson(Map<String, dynamic> json) {
    List<String> strings(String key) => (json[key] as List?)?.cast<String>() ?? const [];
    return CycleAnalysis(
      text: json['analysis'] as String? ?? '',
      themes: strings('themes'),
      keywords: strings('keywords'),
      emotions: strings('emotions'),
      recommendedGenre: json['recommended_genre'] as String? ?? '',
      titles: strings('title_suggestions'),
      openings: strings('opening_suggestions'),
    );
  }

  final String text;
  final List<String> themes;
  final List<String> keywords;
  final List<String> emotions;
  final String recommendedGenre;
  final List<String> titles;
  final List<String> openings;
}
