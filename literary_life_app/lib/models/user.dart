class User {
  const User({
    required this.id,
    required this.nickname,
    required this.email,
    required this.userCode,
    this.bio = '',
  });

  factory User.fromJson(Map<String, dynamic> json) => User(
    id: json['id'] as int,
    nickname: json['nickname'] as String,
    email: json['email'] as String,
    userCode: json['user_code'] as String,
    bio: json['bio'] as String? ?? '',
  );

  final int id;
  final String nickname;
  final String email;
  final String userCode;
  final String bio;

  Map<String, dynamic> toJson() => {
    'id': id,
    'nickname': nickname,
    'email': email,
    'user_code': userCode,
    'bio': bio,
  };
}

class ProfileStats {
  const ProfileStats({
    required this.works,
    required this.publishedWorks,
    required this.cycles,
    required this.inspirations,
    required this.bookmarks,
  });

  factory ProfileStats.fromJson(Map<String, dynamic> json) => ProfileStats(
    works: json['works'] as int,
    publishedWorks: json['published_works'] as int,
    cycles: json['cycles'] as int,
    inspirations: json['inspirations'] as int,
    bookmarks: json['bookmarks'] as int,
  );

  final int works;
  final int publishedWorks;
  final int cycles;
  final int inspirations;
  final int bookmarks;
}
