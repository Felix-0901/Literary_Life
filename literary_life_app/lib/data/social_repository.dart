import '../core/api/api_client.dart';
import '../models/social.dart';

class FriendRepository {
  const FriendRepository(this._api);

  final ApiClient _api;

  Future<List<Friend>> friends() async =>
      (await _api.getList('/friends/')).map(Friend.fromJson).toList();

  Future<List<Friend>> pending() async =>
      (await _api.getList('/friends/pending')).map(Friend.fromJson).toList();

  Future<List<UserSearchResult>> search(String text) async => (await _api.getList(
    '/friends/search',
    query: {'q': text},
  )).map(UserSearchResult.fromJson).toList();

  Future<void> invite(int userId) => _api.post('/friends/request', body: {'addressee_id': userId});

  Future<void> accept(int requestId) => _api.put('/friends/$requestId/accept');

  Future<void> remove(int friendshipId) => _api.delete('/friends/$friendshipId');
}

class GroupRepository {
  const GroupRepository(this._api);

  final ApiClient _api;

  Future<List<Group>> list() async => (await _api.getList('/groups/')).map(Group.fromJson).toList();

  Future<Group> create(String name, String description) async =>
      Group.fromJson(await _api.post('/groups/', body: {'name': name, 'description': description}));

  Future<void> join(String inviteCode) =>
      _api.post('/groups/join', body: {'invite_code': inviteCode});

  Future<void> leave(int groupId) => _api.post('/groups/$groupId/leave');

  Future<List<GroupMember>> members(int groupId) async =>
      (await _api.getList('/groups/$groupId/members')).map(GroupMember.fromJson).toList();
}
