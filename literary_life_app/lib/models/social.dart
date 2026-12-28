import 'records.dart';

class Friend {
  const Friend({required this.id, required this.friendId, required this.nickname});

  factory Friend.fromJson(Map<String, dynamic> json) => Friend(
    id: json['id'] as int,
    friendId: json['friend_id'] as int,
    nickname: json['friend_nickname'] as String? ?? '未命名',
  );

  /// 好友關係的編號，接受或移除時使用。
  final int id;

  /// 對方的使用者編號，分享時使用。
  final int friendId;
  final String nickname;
}

enum Relationship { none, requested, incoming, friends }

class UserSearchResult {
  const UserSearchResult({
    required this.id,
    required this.nickname,
    required this.userCode,
    required this.bio,
    required this.relationship,
  });

  factory UserSearchResult.fromJson(Map<String, dynamic> json) => UserSearchResult(
    id: json['id'] as int,
    nickname: json['nickname'] as String,
    userCode: json['user_code'] as String,
    bio: json['bio'] as String? ?? '',
    relationship: Relationship.values.asNameMap()[json['relationship']] ?? Relationship.none,
  );

  final int id;
  final String nickname;
  final String userCode;
  final String bio;
  final Relationship relationship;

  UserSearchResult withRelationship(Relationship value) => UserSearchResult(
    id: id,
    nickname: nickname,
    userCode: userCode,
    bio: bio,
    relationship: value,
  );
}

class Group {
  const Group({
    required this.id,
    required this.name,
    required this.description,
    required this.inviteCode,
    required this.ownerId,
    required this.createdAt,
    required this.memberCount,
  });

  factory Group.fromJson(Map<String, dynamic> json) => Group(
    id: json['id'] as int,
    name: json['name'] as String,
    description: json['description'] as String? ?? '',
    inviteCode: json['invite_code'] as String,
    ownerId: json['owner_id'] as int,
    createdAt: parseTime(json['created_at']),
    memberCount: json['member_count'] as int? ?? 1,
  );

  final int id;
  final String name;
  final String description;
  final String inviteCode;
  final int ownerId;
  final DateTime createdAt;
  final int memberCount;
}

class GroupMember {
  const GroupMember({required this.userId, required this.nickname, required this.isOwner});

  factory GroupMember.fromJson(Map<String, dynamic> json) => GroupMember(
    userId: json['user_id'] as int,
    nickname: json['nickname'] as String? ?? '未命名',
    isOwner: json['role'] == 'owner',
  );

  final int userId;
  final String nickname;
  final bool isOwner;
}
