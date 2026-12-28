"""靈感、創作週期、每日一句、好友與群組。"""

from datetime import UTC, date, datetime, timedelta

import pytest
from sqlalchemy import select

from app.core import clock
from app.models import Friend, Notification, Quote, WritingCycle

# ── 靈感 ──────────────────────────────────────────────────────────────────────


def test_inspiration_time_can_be_corrected(sign_up):
    user = sign_up()
    created = user.post("/api/inspirations/", {"object_or_event": "雨"})
    updated = user.put(
        f"/api/inspirations/{created['id']}",
        {"event_time": "2026-12-01T08:30:00+08:00", "feeling": None},
    )
    assert datetime.fromisoformat(updated["event_time"]) == datetime(2026, 12, 1, 0, 30, tzinfo=UTC)
    assert updated["object_or_event"] == "雨"


def test_inspirations_are_private(sign_up):
    owner, other = sign_up(), sign_up()
    log = owner.post("/api/inspirations/", {"object_or_event": "雨"})["id"]
    other.get(f"/api/inspirations/{log}", expect=404)
    other.put(f"/api/inspirations/{log}", {"feeling": "x"}, expect=404)
    other.delete(f"/api/inspirations/{log}", expect=404)
    assert other.get("/api/inspirations/") == []


def test_search_matches_any_field_and_treats_wildcards_literally(sign_up):
    user = sign_up()
    user.post("/api/inspirations/", {"object_or_event": "折扣 100% 的書", "location": "台北"})
    user.post("/api/inspirations/", {"object_or_event": "雨", "feeling": "安靜"})

    def found(**params):
        return [i["object_or_event"] for i in user.get("/api/inspirations/", params=params)]

    assert found(keyword="安靜") == ["雨"]
    assert found(keyword="台北", object_or_event="書") == ["折扣 100% 的書"]
    assert found(keyword="%") == ["折扣 100% 的書"]
    assert found(keyword="_") == []


# ── 創作週期 ──────────────────────────────────────────────────────────────────


def test_only_one_cycle_can_be_active(sign_up):
    user = sign_up()
    user.get("/api/cycles/current", expect=404)
    cycle = user.post("/api/cycles/", {"cycle_type": 7})
    start, end = (date.fromisoformat(cycle[key]) for key in ("start_date", "end_date"))
    assert end - start == timedelta(days=7)
    assert user.post("/api/cycles/", expect=400, json={"cycle_type": 3})["detail"] == (
        "你已經有一個進行中的週期"
    )
    assert user.put(f"/api/cycles/{cycle['id']}/end")["status"] == "completed"
    user.put(f"/api/cycles/{cycle['id']}/end", expect=400)
    user.post("/api/cycles/", {"cycle_type": 3})


def test_an_expired_cycle_does_not_block_a_new_one(db, sign_up):
    user = sign_up()
    user.post("/api/cycles/", {"cycle_type": 3})
    cycle = db.scalar(select(WritingCycle))
    cycle.end_date = clock.today() - timedelta(days=1)
    db.commit()
    user.post("/api/cycles/", {"cycle_type": 7})
    assert [c["status"] for c in user.get("/api/cycles/")] == ["active", "completed"]


@pytest.mark.parametrize(
    ("moment", "expected"),
    [
        (datetime(2026, 12, 27, 15, 59, tzinfo=UTC), date(2026, 12, 27)),
        (datetime(2026, 12, 27, 16, 0, tzinfo=UTC), date(2026, 12, 28)),
        (datetime(2026, 12, 27, 23, 0), date(2026, 12, 28)),  # noqa: DTZ001
    ],
)
def test_days_change_at_midnight_in_taipei(moment, expected):
    """主機使用 UTC；若直接取 UTC 日期，台灣早上八點以前都會算成前一天。"""
    assert clock.local_date(moment) == expected


def test_linked_inspirations_must_fall_inside_the_completed_cycle(db, sign_up):
    user = sign_up()
    cycle = user.post("/api/cycles/", {"cycle_type": 3})["id"]
    inside = user.post("/api/inspirations/", {"object_or_event": "期間內"})["id"]
    outside = user.post(
        "/api/inspirations/", {"object_or_event": "太早", "event_time": "2020-01-01T00:00:00Z"}
    )["id"]
    recorded_in_cycle = user.post(
        "/api/inspirations/",
        {"object_or_event": "補記", "event_time": "2020-01-01T00:00:00Z", "cycle_id": cycle},
    )["id"]
    body = {"title": "t", "content": "c", "completed_cycle_id": cycle}
    assert user.post("/api/works/", body, expect=400)["detail"] == "只能選擇已完成的週期"
    user.put(f"/api/cycles/{cycle}/end")
    user.post("/api/works/", {**body, "inspiration_ids": [outside]}, expect=400)
    work = user.post("/api/works/", {**body, "inspiration_ids": [inside, recorded_in_cycle]})
    assert work["completed_cycle_status"] == "completed"


# ── 每日一句 ──────────────────────────────────────────────────────────────────


def test_daily_quote_is_stable_within_a_day_and_changes_the_next(client, monkeypatch):
    first = client.get("/api/quotes/daily").json()
    assert all(client.get("/api/quotes/daily").json() == first for _ in range(3))
    tomorrow = clock.today() + timedelta(days=1)
    monkeypatch.setattr("app.services.quotes.today", lambda: tomorrow)
    assert client.get("/api/quotes/daily").json()["id"] != first["id"]


def test_random_quote_can_avoid_the_one_on_screen(client, db):
    quotes = db.scalars(select(Quote).order_by(Quote.id)).all()
    for extra in quotes[2:]:
        db.delete(extra)
    db.commit()
    shown = quotes[0].id
    for _ in range(5):
        assert client.get(f"/api/quotes/random?exclude={shown}").json()["id"] == quotes[1].id
    db.delete(quotes[1])
    db.commit()
    assert client.get(f"/api/quotes/random?exclude={shown}").json()["id"] == shown


def test_built_in_quotes_all_name_their_source(client, db):
    quotes = db.scalars(select(Quote)).all()
    assert len(quotes) >= 40
    assert all(quote.author and quote.source for quote in quotes)


def test_favorite_quotes(client, sign_up):
    user = sign_up()
    quote = client.get("/api/quotes/daily").json()["id"]
    for _ in range(2):
        user.put(f"/api/quotes/{quote}/favorite", expect=204)
    user.put("/api/quotes/999999/favorite", expect=404)
    assert user.get("/api/quotes/daily")["is_favorite"] is True
    assert client.get("/api/quotes/daily").json()["is_favorite"] is False
    assert [q["id"] for q in user.get("/api/quotes/favorites")] == [quote]
    user.delete(f"/api/quotes/{quote}/favorite")
    assert user.get("/api/quotes/favorites") == []


def test_public_quote_endpoint_tolerates_an_expired_token(client):
    response = client.get("/api/quotes/daily", headers={"Authorization": "Bearer expired"})
    assert response.status_code == 200


# ── 好友 ──────────────────────────────────────────────────────────────────────


def test_friend_request_lifecycle(sign_up):
    alice, bob = sign_up("Alice"), sign_up("Bob")
    request = alice.post("/api/friends/request", {"addressee_id": bob.id})
    pending = bob.get("/api/friends/pending")
    assert [(p["requester_id"], p["friend_nickname"]) for p in pending] == [(alice.id, "Alice")]
    assert bob.get("/api/notifications/")[0]["type"] == "friend_request"

    alice.put(f"/api/friends/{request['id']}/accept", expect=404)  # 不能替對方答應
    bob.put(f"/api/friends/{request['id']}/accept")
    assert alice.get("/api/notifications/")[0]["type"] == "friend_accepted"
    assert [f["friend_nickname"] for f in alice.get("/api/friends/")] == ["Bob"]
    assert [f["friend_id"] for f in bob.get("/api/friends/")] == [alice.id]


def test_a_pair_can_only_have_one_relationship(sign_up):
    alice, bob = sign_up(), sign_up()
    alice.post("/api/friends/request", {"addressee_id": bob.id})
    for sender, receiver in ((alice, bob), (bob, alice)):
        body = {"addressee_id": receiver.id}
        assert sender.post("/api/friends/request", body, expect=400)["detail"] == (
            "已經是好友或已發送邀請"
        )
    alice.post("/api/friends/request", {"addressee_id": alice.id}, expect=400)
    alice.post("/api/friends/request", {"addressee_id": 999_999}, expect=404)


def test_requests_can_be_declined_and_friends_removed(db, sign_up):
    alice, bob, clara = sign_up(), sign_up(), sign_up()
    request = alice.post("/api/friends/request", {"addressee_id": bob.id})["id"]
    clara.delete(f"/api/friends/{request}", expect=404)
    bob.delete(f"/api/friends/{request}")
    assert db.scalars(select(Friend)).all() == []
    friendship = alice.befriend(bob)
    alice.delete(f"/api/friends/{friendship}")
    assert bob.get("/api/friends/") == []


def test_user_search_never_reveals_email_addresses(sign_up):
    alice, bob = sign_up("Alice"), sign_up("周既明")
    code = bob.user_code

    def search(text):
        return alice.get("/api/friends/search", params={"q": text})

    for text in (code, f"#{code}", "既明", bob.email.upper()):
        results = search(text)
        assert [r["id"] for r in results] == [bob.id], text
        assert "email" not in results[0]
    assert search("example.com") == []
    assert search("user") == []
    assert search("%") == []
    assert search("Alice") == []


def test_search_reports_the_existing_relationship(sign_up):
    alice, bob = sign_up("Alice"), sign_up("Bob")

    def relationship(viewer, name):
        return viewer.get("/api/friends/search", params={"q": name})[0]["relationship"]

    assert relationship(alice, "Bob") == "none"
    request = alice.post("/api/friends/request", {"addressee_id": bob.id})["id"]
    assert (relationship(alice, "Bob"), relationship(bob, "Alice")) == ("requested", "incoming")
    bob.put(f"/api/friends/{request}/accept")
    assert relationship(alice, "Bob") == "friends"


# ── 群組 ──────────────────────────────────────────────────────────────────────


def test_group_membership(sign_up):
    owner, member, outsider = sign_up("建立者"), sign_up("成員"), sign_up()
    group = owner.post("/api/groups/", {"name": "夜讀會", "description": "每週一篇"})
    path = f"/api/groups/{group['id']}"
    assert group["member_count"] == 1

    member.post("/api/groups/join", {"invite_code": group["invite_code"]})
    member.post("/api/groups/join", {"invite_code": group["invite_code"]}, expect=400)
    member.post("/api/groups/join", {"invite_code": "NOPE00"}, expect=404)
    assert [(m["nickname"], m["role"]) for m in member.get(f"{path}/members")] == [
        ("建立者", "owner"),
        ("成員", "member"),
    ]
    assert member.get("/api/groups/")[0]["member_count"] == 2
    outsider.get(f"{path}/members", expect=403)

    member.post(f"{path}/members", {"user_id": outsider.id}, expect=403)
    owner.post(f"{path}/members", {"user_id": 999_999}, expect=404)
    owner.post(f"{path}/members", {"user_id": outsider.id})

    owner.post(f"{path}/leave", expect=400)
    member.post(f"{path}/leave", expect=204)
    assert member.get("/api/groups/") == []


# ── 通知 ──────────────────────────────────────────────────────────────────────


def test_notifications_can_be_read_one_by_one_or_all_at_once(db, sign_up):
    user, other = sign_up(), sign_up()
    db.add_all(Notification(user_id=user.id, type="response", title=f"第 {i} 則") for i in range(3))
    db.commit()
    first = user.get("/api/notifications/")[0]["id"]
    assert user.get("/api/notifications/unread-count") == {"unread": 3}
    other.put(f"/api/notifications/{first}/read")
    assert user.get("/api/notifications/unread-count") == {"unread": 3}
    user.put(f"/api/notifications/{first}/read")
    assert user.get("/api/notifications/unread-count") == {"unread": 2}
    user.put("/api/notifications/read-all")
    assert user.get("/api/notifications/unread-count") == {"unread": 0}
    assert len(user.get("/api/notifications/?limit=2&skip=2")) == 1
