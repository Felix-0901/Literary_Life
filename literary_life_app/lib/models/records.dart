/// 後端的時間都帶時區；顯示與計算一律先轉成裝置所在時區。
DateTime parseTime(Object? value) => DateTime.parse(value! as String).toLocal();

DateTime? parseOptionalDate(Object? value) =>
    value == null ? null : DateTime.parse(value as String);

class Quote {
  const Quote({
    required this.id,
    required this.content,
    required this.author,
    this.source = '',
    this.isFavorite = false,
  });

  factory Quote.fromJson(Map<String, dynamic> json) => Quote(
    id: json['id'] as int,
    content: json['content'] as String,
    author: json['author'] as String? ?? '佚名',
    source: json['source'] as String? ?? '',
    isFavorite: json['is_favorite'] as bool? ?? false,
  );

  final int id;
  final String content;
  final String author;
  final String source;
  final bool isFavorite;

  Quote withFavorite(bool value) =>
      Quote(id: id, content: content, author: author, source: source, isFavorite: value);
}

class Inspiration {
  const Inspiration({
    required this.id,
    required this.userId,
    required this.eventTime,
    this.cycleId,
    this.location = '',
    this.objectOrEvent = '',
    this.detailText = '',
    this.feeling = '',
    this.keywords = '',
  });

  factory Inspiration.fromJson(Map<String, dynamic> json) => Inspiration(
    id: json['id'] as int,
    userId: json['user_id'] as int,
    cycleId: json['cycle_id'] as int?,
    eventTime: parseTime(json['event_time']),
    location: json['location'] as String? ?? '',
    objectOrEvent: json['object_or_event'] as String? ?? '',
    detailText: json['detail_text'] as String? ?? '',
    feeling: json['feeling'] as String? ?? '',
    keywords: json['keywords'] as String? ?? '',
  );

  final int id;
  final int userId;
  final int? cycleId;
  final DateTime eventTime;
  final String location;
  final String objectOrEvent;
  final String detailText;
  final String feeling;
  final String keywords;

  String get headline => [
    objectOrEvent,
    detailText,
    feeling,
    location,
  ].firstWhere((text) => text.isNotEmpty, orElse: () => '未命名的靈感');

  /// 使用者可能以頓號、逗號或空白分隔關鍵字。
  List<String> get keywordList => [
    for (final word in keywords.split(RegExp(r'[\s、,，#]+')))
      if (word.isNotEmpty) word,
  ];
}

/// 新增或編輯靈感時送出的內容。
class InspirationDraft {
  const InspirationDraft({
    required this.eventTime,
    this.location = '',
    this.objectOrEvent = '',
    this.detailText = '',
    this.feeling = '',
    this.keywords = '',
  });

  final DateTime eventTime;
  final String location;
  final String objectOrEvent;
  final String detailText;
  final String feeling;
  final String keywords;

  Map<String, dynamic> toJson() => {
    'event_time': eventTime.toUtc().toIso8601String(),
    'location': location,
    'object_or_event': objectOrEvent,
    'detail_text': detailText,
    'feeling': feeling,
    'keywords': keywords,
  };
}

class WritingCycle {
  const WritingCycle({
    required this.id,
    required this.days,
    required this.startDate,
    required this.endDate,
    required this.isActive,
  });

  factory WritingCycle.fromJson(Map<String, dynamic> json) => WritingCycle(
    id: json['id'] as int,
    days: json['cycle_type'] as int,
    startDate: DateTime.parse(json['start_date'] as String),
    endDate: DateTime.parse(json['end_date'] as String),
    isActive: json['status'] == 'active',
  );

  final int id;
  final int days;
  final DateTime startDate;
  final DateTime endDate;
  final bool isActive;

  int daysRemaining(DateTime now) {
    // 以 UTC 的日期相減，避免日光節約時間造成 23 小時的一天。
    final today = DateTime.utc(now.year, now.month, now.day);
    final end = DateTime.utc(endDate.year, endDate.month, endDate.day);
    return end.difference(today).inDays.clamp(0, days);
  }

  int daysElapsed(DateTime now) => days - daysRemaining(now);
}

class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.isRead,
    required this.createdAt,
    this.relatedWorkId,
  });

  factory AppNotification.fromJson(Map<String, dynamic> json) => AppNotification(
    id: json['id'] as int,
    type: json['type'] as String? ?? '',
    title: json['title'] as String? ?? '',
    body: json['body'] as String? ?? '',
    relatedWorkId: json['related_work_id'] as int?,
    isRead: json['is_read'] as bool? ?? false,
    createdAt: parseTime(json['created_at']),
  );

  final int id;
  final String type;
  final String title;
  final String body;
  final int? relatedWorkId;
  final bool isRead;
  final DateTime createdAt;

  AppNotification asRead() => AppNotification(
    id: id,
    type: type,
    title: title,
    body: body,
    relatedWorkId: relatedWorkId,
    isRead: true,
    createdAt: createdAt,
  );
}

class Announcement {
  const Announcement({
    required this.id,
    required this.title,
    required this.content,
    required this.updatedAt,
  });

  factory Announcement.fromJson(Map<String, dynamic> json) => Announcement(
    id: json['id'] as int,
    title: json['title'] as String? ?? '',
    content: json['content'] as String? ?? '',
    updatedAt: json['updated_at'] as String? ?? '',
  );

  final int id;
  final String title;
  final String content;
  final String updatedAt;

  /// 公告內容更新後視為新的公告，即使使用者選過「今日不再顯示」。
  String get signature => '$id@$updatedAt';
}
