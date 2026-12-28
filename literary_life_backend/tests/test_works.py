import pytest
from sqlalchemy import event, func, select, update

from app.core.database import engine
from app.models import Notification, Response, WorkShare


def test_private_work_is_hidden_until_published(sign_up):
    author, reader = sign_up("作者"), sign_up("讀者")
    work = author.write()

    reader.get(f"/api/works/{work}", expect=403)
    reader.get(f"/api/responses/work/{work}", expect=403)
    reader.get(f"/api/works/{work}/inspirations", expect=403)
    reader.post("/api/responses/", {"work_id": work, "content": "x"}, expect=403)
    reader.put(f"/api/works/{work}/bookmark", expect=403)

    author.post(f"/api/works/{work}/publish", expect=200)
    assert reader.get(f"/api/works/{work}")["author_nickname"] == "作者"
    reader.post("/api/responses/", {"work_id": work, "content": "很好"})
    assert reader.get(f"/api/works/{work}")["response_count"] == 1


def test_only_the_author_can_change_a_work(sign_up):
    author, other = sign_up(), sign_up()
    work = author.write(publish=True)
    other.put(f"/api/works/{work}", {"title": "改掉"}, expect=404)
    other.post(f"/api/works/{work}/unpublish", expect=404)
    other.delete(f"/api/works/{work}", expect=404)
    assert author.get(f"/api/works/{work}")["title"] == "雨停之前"


@pytest.mark.parametrize(
    ("fields", "message"),
    [
        ({"title": "長" * 201}, "標題不可超過 200 個字元"),
        ({"title": "  "}, "標題不可空白"),
        ({"content": ""}, "內容不可空白"),
        ({"work_type": "novel"}, "作品類型格式不正確"),
        ({"cycle_id": 2**40}, "cycle_id格式不正確"),
    ],
)
def test_invalid_input_is_a_422_not_a_500(sign_up, fields, message):
    body = {"title": "t", "content": "c", **fields}
    assert sign_up().post("/api/works/", body, expect=422)["detail"] == message


def test_cycles_must_belong_to_the_author(sign_up):
    author, other = sign_up(), sign_up()
    cycle = other.post("/api/cycles/", {"cycle_type": 3})["id"]
    body = {"title": "t", "content": "c", "cycle_id": cycle}
    assert author.post("/api/works/", body, expect=400)["detail"] == "無效的創作週期"


def test_null_fields_in_an_update_are_ignored(sign_up):
    author = sign_up()
    work = author.write()
    assert author.put(f"/api/works/{work}", {"title": None, "genre": None})["title"] == "雨停之前"


def test_leading_whitespace_in_content_is_preserved(sign_up):
    author = sign_up()
    work = author.write(content="　　縮排\n\n　　也是詩的一部分\n")
    assert author.get(f"/api/works/{work}")["content"] == "　　縮排\n\n　　也是詩的一部分\n"


def test_nul_characters_are_stripped(sign_up):
    author = sign_up()
    assert (
        author.post("/api/responses/", {"work_id": author.write(), "content": "好\x00的"})[
            "content"
        ]
        == "好的"
    )


def test_visibility_cannot_claim_public_without_publishing(sign_up):
    author = sign_up()
    work = author.post("/api/works/", {"title": "t", "content": "c", "visibility": "public"})
    assert (work["is_published"], work["visibility"]) == (False, "private")
    updated = author.put(f"/api/works/{work['id']}", {"visibility": "public"})
    assert updated["visibility"] == "private"
    published = author.post(f"/api/works/{work['id']}/publish", expect=200)
    assert (published["is_published"], published["visibility"]) == (True, "public")
    assert author.put(f"/api/works/{work['id']}", {"visibility": "private"})["is_published"] is True


def test_hashtags_are_normalised(sign_up):
    author = sign_up()
    work = author.post("/api/works/", {"title": "t", "content": "c", "hashtags": "雨 #台北 雨 #"})
    assert work["hashtags"] == "#雨 #台北"


def test_listing_supports_filters_and_pages(sign_up):
    author = sign_up()
    ids = [author.write(f"{i}", work_type="life" if i % 2 else "literary") for i in range(5)]
    assert [w["id"] for w in author.get("/api/works/?limit=2")] == [ids[4], ids[3]]
    assert [w["id"] for w in author.get("/api/works/?limit=2&skip=4")] == [ids[0]]
    assert len(author.get("/api/works/?work_type=life")) == 2
    author.post(f"/api/works/{ids[1]}/publish", expect=200)
    assert [w["id"] for w in author.get("/api/works/?is_published=true")] == [ids[1]]
    assert len(author.get("/api/works/?is_published=false")) == 4


def test_inspirations_can_be_linked_and_replaced(sign_up):
    author, other = sign_up(), sign_up()
    first = author.post("/api/inspirations/", {"object_or_event": "雨"})["id"]
    second = author.post("/api/inspirations/", {"object_or_event": "貓"})["id"]
    foreign = other.post("/api/inspirations/", {"object_or_event": "別人的"})["id"]

    work = author.write(inspiration_ids=[first])
    assert author.get(f"/api/works/{work}")["inspiration_ids"] == [first]
    author.put(f"/api/works/{work}", {"inspiration_ids": [second, foreign]}, expect=400)
    assert author.put(f"/api/works/{work}", {"inspiration_ids": [second]})["inspiration_ids"] == [
        second
    ]
    assert author.put(f"/api/works/{work}", {"title": "只改標題"})["inspiration_ids"] == [second]


def test_deleting_a_work_removes_everything_attached_to_it(db, sign_up):
    author, reader = sign_up(), sign_up()
    author.befriend(reader)
    work = author.write(publish=True)
    author.post("/api/shares/", {"work_id": work, "target_type": "friend"})
    reader.post("/api/responses/", {"work_id": work, "content": "x"})
    reader.put(f"/api/works/{work}/bookmark")
    author.delete(f"/api/works/{work}")

    author.get(f"/api/works/{work}", expect=404)
    assert reader.get("/api/works/bookmarks") == []
    for model in (Response, WorkShare):
        assert db.scalar(select(func.count()).select_from(model)) == 0
    assert db.scalars(select(Notification.type).order_by(Notification.id)).all() == [
        "friend_request",
        "friend_accepted",
    ]


def test_bookmarks_persist_and_follow_visibility(sign_up):
    author, reader = sign_up(), sign_up()
    work = author.write(publish=True)
    for _ in range(2):  # 重複收藏不會出錯
        assert reader.put(f"/api/works/{work}/bookmark")["is_bookmarked"] is True
    assert reader.get(f"/api/works/{work}")["is_bookmarked"] is True
    assert author.get(f"/api/works/{work}")["is_bookmarked"] is False
    assert [w["id"] for w in reader.get("/api/works/bookmarks")] == [work]

    author.post(f"/api/works/{work}/unpublish", expect=200)
    assert reader.get("/api/works/bookmarks") == []

    author.post(f"/api/works/{work}/publish", expect=200)
    reader.delete(f"/api/works/{work}/bookmark", expect=200)
    assert reader.get("/api/works/bookmarks") == []


# ── 分享與動態 ────────────────────────────────────────────────────────────────


def feed_ids(account, query=""):
    return [item["work_id"] for item in account.get(f"/api/shares/feed{query}")]


def test_friend_share_reaches_only_the_selected_friend(sign_up):
    alice, bob, clara = sign_up("Alice"), sign_up("Bob"), sign_up("Clara")
    alice.befriend(bob)
    alice.befriend(clara)
    work = alice.write()
    alice.post("/api/shares/", {"work_id": work, "target_type": "friend", "target_ids": [bob.id]})

    assert bob.get(f"/api/works/{work}")["title"] == "雨停之前"
    clara.get(f"/api/works/{work}", expect=403)
    assert feed_ids(bob) == [work]
    assert feed_ids(clara) == []
    notice = bob.get("/api/notifications/")[0]
    assert (notice["type"], notice["related_work_id"]) == ("share", work)
    assert "share" not in [n["type"] for n in clara.get("/api/notifications/")]


def test_sharing_without_targets_means_all_friends_or_groups(sign_up):
    alice, bob = sign_up(), sign_up()
    alice.befriend(bob)
    work = alice.write()
    alice.post("/api/shares/", {"work_id": work, "target_type": "friend"})
    bob.get(f"/api/works/{work}")
    alice.post("/api/shares/", {"work_id": work, "target_type": "group"}, expect=400)


def test_cannot_share_to_strangers_or_foreign_groups(sign_up):
    alice, stranger = sign_up(), sign_up()
    group = stranger.post("/api/groups/", {"name": "別人的群組"})["id"]
    work = alice.write()
    for target_type, target in (("friend", stranger.id), ("group", group)):
        body = {"work_id": work, "target_type": target_type, "target_ids": [target]}
        alice.post("/api/shares/", body, expect=400)


def test_unpublished_works_of_others_look_nonexistent_when_sharing(sign_up):
    alice, bob = sign_up(), sign_up()
    body = {"work_id": alice.write(), "target_type": "public"}
    bob.post("/api/shares/", body, expect=404)


def test_group_share_is_visible_to_members_only(sign_up):
    alice, bob, outsider = sign_up("Alice"), sign_up(), sign_up()
    group = alice.post("/api/groups/", {"name": "夜讀會"})
    bob.post("/api/groups/join", {"invite_code": group["invite_code"].lower()})
    work = alice.write()
    alice.post("/api/shares/", {"work_id": work, "target_type": "group"})

    assert [w["id"] for w in bob.get(f"/api/groups/{group['id']}/works")] == [work]
    assert feed_ids(bob) == [work]
    outsider.get(f"/api/groups/{group['id']}/works", expect=403)
    outsider.get(f"/api/works/{work}", expect=403)
    assert "夜讀會" in bob.get("/api/notifications/")[0]["body"]


def test_reader_reshares_stop_working_once_the_author_unpublishes(sign_up):
    """讀者轉分享不等於作者授權：取消發布之後，內容不應該繼續留在別人的動態裡。"""
    author, reader, friend = sign_up(), sign_up(), sign_up()
    reader.befriend(friend)
    work = author.write(publish=True)
    reader.post("/api/shares/", {"work_id": work, "target_type": "friend"})
    assert friend.get("/api/shares/feed")[0]["shared_by_nickname"] == reader.nickname

    author.post(f"/api/works/{work}/unpublish", expect=200)
    friend.get(f"/api/works/{work}", expect=403)
    assert feed_ids(friend) == []


def test_direct_shares_from_the_author_survive_unpublishing(db, sign_up):
    author, friend, stranger = sign_up(), sign_up(), sign_up()
    author.befriend(friend)
    work = author.write(publish=True)
    author.post("/api/shares/", {"work_id": work, "target_type": "friend"})
    author.post(f"/api/works/{work}/unpublish", expect=200)
    friend.get(f"/api/works/{work}")
    stranger.get(f"/api/works/{work}", expect=403)

    # 3.0 之前的分享沒有記錄分享者，維持原本可讀的行為。
    db.execute(update(WorkShare).values(shared_by_id=None))
    db.commit()
    friend.get(f"/api/works/{work}")


def test_repeated_shares_do_not_pile_up(db, sign_up):
    author, friend = sign_up(), sign_up()
    author.befriend(friend)
    work = author.write()
    for message in ("第一次", "再一次"):
        author.post("/api/shares/", {"work_id": work, "target_type": "friend", "message": message})
    assert db.scalars(select(WorkShare.message)).all() == ["再一次"]
    types = [n["type"] for n in friend.get("/api/notifications/")]
    assert types.count("share") == 1


def test_republishing_moves_a_work_to_the_top_but_readers_cannot(sign_up):
    author, reader = sign_up(), sign_up()
    old, new = author.write("舊", publish=True), author.write("新", publish=True)
    assert feed_ids(reader) == [new, old]
    reader.post("/api/shares/", {"work_id": old, "target_type": "public"})
    assert feed_ids(reader) == [new, old]
    author.post(f"/api/works/{old}/publish", expect=200)
    assert feed_ids(reader) == [old, new]


def test_feed_pages_contain_distinct_works(sign_up):
    author, reader = sign_up(), sign_up()
    author.befriend(reader)
    works = [author.write(f"{i}", publish=True) for i in range(4)]
    for work in works:
        author.post("/api/shares/", {"work_id": work, "target_type": "friend"})
    newest_first = works[::-1]
    assert feed_ids(reader, "?limit=3") == newest_first[:3]
    assert feed_ids(reader, "?limit=3&skip=3") == newest_first[3:]
    assert feed_ids(reader, "?work_type=life") == []


def test_list_endpoints_use_a_constant_number_of_queries(sign_up):
    author, reader = sign_up(), sign_up()
    group = author.post("/api/groups/", {"name": "群組"})
    reader.post("/api/groups/join", {"invite_code": group["invite_code"]})
    paths = [
        "/api/works/?public=true",
        "/api/shares/feed",
        f"/api/groups/{group['id']}/works",
        "/api/works/bookmarks",
    ]

    def add_work() -> None:
        inspiration = author.post("/api/inspirations/", {"object_or_event": "雨"})["id"]
        work = author.write(publish=True, inspiration_ids=[inspiration])
        author.post("/api/shares/", {"work_id": work, "target_type": "group"})
        reader.post("/api/responses/", {"work_id": work, "content": "x"})
        reader.put(f"/api/works/{work}/bookmark")

    def count_queries(path: str) -> int:
        statements = []

        def record(*args: object) -> None:
            statements.append(args[2])

        event.listen(engine, "before_cursor_execute", record)
        try:
            reader.get(path)
        finally:
            event.remove(engine, "before_cursor_execute", record)
        return len(statements)

    add_work()
    before = [count_queries(path) for path in paths]
    for _ in range(5):
        add_work()
    assert [count_queries(path) for path in paths] == before
