from datetime import timedelta

import bcrypt
import jwt
import pytest
from sqlalchemy import select

from app.core.clock import utcnow
from app.core.config import get_settings
from app.models import AuthSession, Group, GroupMember, LiteraryWork, User, WorkShare


def login(client, email, password="correct-horse", **extra):
    return client.post("/api/auth/login", json={"email": email, "password": password, **extra})


def test_register_returns_a_usable_token_and_profile(sign_up):
    user = sign_up("小滿")
    me = user.get("/api/auth/me")
    assert me["nickname"] == "小滿"
    assert me["email"] == user.email
    assert len(me["user_code"]) == 6


def test_email_is_unique_regardless_of_case(client, sign_up):
    sign_up(email="Reader@Example.com")
    response = client.post(
        "/api/auth/register",
        json={
            "nickname": "x",
            "email": "reader@example.com",
            "password": "correct-horse",
            "confirm_password": "correct-horse",
        },
    )
    assert response.status_code == 400
    assert response.json()["detail"] == "此 Email 已被註冊"
    assert login(client, "READER@example.com").status_code == 200


@pytest.mark.parametrize(
    ("overrides", "status", "message"),
    [
        ({"nickname": "   "}, 422, "暱稱不可空白"),
        ({"nickname": "長" * 51}, 422, "暱稱不可超過 50 個字元"),
        ({"email": "not-an-email"}, 422, "電子郵件格式不正確"),
        ({"password": "short", "confirm_password": "short"}, 422, "密碼至少 8 個字元"),
        ({"confirm_password": "different"}, 400, "密碼不一致"),
    ],
)
def test_registration_errors_are_readable_sentences(client, overrides, status, message):
    payload = {
        "nickname": "小滿",
        "email": "a@example.com",
        "password": "correct-horse",
        "confirm_password": "correct-horse",
        **overrides,
    }
    response = client.post("/api/auth/register", json=payload)
    assert response.status_code == status
    # 2.x App 直接把 detail 顯示在畫面上，因此必須是字串。
    assert response.json()["detail"] == message


def test_wrong_password_and_unknown_email_look_the_same(client, sign_up):
    user = sign_up()
    wrong = login(client, user.email, "wrong-password")
    unknown = login(client, "nobody@example.com", "wrong-password")
    assert wrong.status_code == unknown.status_code == 401
    assert wrong.json() == unknown.json()


@pytest.mark.parametrize("password", ["secret123", "a" * 80])
def test_legacy_bcrypt_password_is_upgraded_on_login(client, db, password):
    """2.x 以 bcrypt 儲存，且超過 72 位元組的密碼會被截斷；兩者都要能繼續登入。"""
    legacy_hash = bcrypt.hashpw(password.encode()[:72], bcrypt.gensalt(4)).decode()
    db.add(
        User(
            nickname="舊帳號",
            email="Old@example.com",
            password_hash=legacy_hash,
            user_code="000001",
        )
    )
    db.commit()

    assert login(client, "old@example.com", "not-the-password").status_code == 401
    assert login(client, "old@example.com", password).status_code == 200
    db.expire_all()
    assert db.scalar(select(User.password_hash)).startswith("$argon2id$")
    assert login(client, "old@example.com", password).status_code == 200


def test_clients_without_refresh_support_keep_the_long_lived_token(client, sign_up):
    """2.x App 不會換發 token；若拿到 30 分鐘的 token，使用者會不斷被登出。"""
    tokens = sign_up().tokens
    assert tokens["refresh_token"] is None
    assert tokens["expires_in"] == 1440 * 60


def test_refresh_rotates_the_token(client, sign_up):
    first = sign_up(issue_refresh_token=True).tokens
    assert first["expires_in"] == 30 * 60

    second = client.post("/api/auth/refresh", json={"refresh_token": first["refresh_token"]})
    assert second.status_code == 200
    assert second.json()["refresh_token"] != first["refresh_token"]

    third = client.post("/api/auth/refresh", json={"refresh_token": second.json()["refresh_token"]})
    assert third.status_code == 200


def test_retrying_a_refresh_after_a_lost_response_still_works(client, sign_up):
    token = sign_up(issue_refresh_token=True).tokens["refresh_token"]
    for _ in range(2):
        assert client.post("/api/auth/refresh", json={"refresh_token": token}).status_code == 200


def test_reusing_an_old_refresh_token_revokes_the_session(client, db, sign_up):
    user = sign_up(issue_refresh_token=True)
    stolen = user.tokens["refresh_token"]
    current = client.post("/api/auth/refresh", json={"refresh_token": stolen}).json()
    session = db.scalar(select(AuthSession))
    session.rotated_at = utcnow() - timedelta(minutes=5)
    db.commit()

    assert client.post("/api/auth/refresh", json={"refresh_token": stolen}).status_code == 401
    revoked = client.post("/api/auth/refresh", json={"refresh_token": current["refresh_token"]})
    assert revoked.status_code == 401
    user.get("/api/auth/me", expect=401)


def test_logout_invalidates_only_the_current_device(client, sign_up):
    phone = sign_up()
    laptop = login(client, phone.email).json()["access_token"]
    phone.post("/api/auth/logout", expect=200)
    phone.get("/api/auth/me", expect=401)
    response = client.get("/api/auth/me", headers={"Authorization": f"Bearer {laptop}"})
    assert response.status_code == 200


def test_changing_the_password_signs_out_other_devices(client, sign_up):
    user = sign_up()
    other = login(client, user.email).json()["access_token"]
    user.put(
        "/api/auth/password",
        {"current_password": "wrong", "new_password": "new-password"},
        expect=400,
    )
    user.put(
        "/api/auth/password",
        {"current_password": "correct-horse", "new_password": "new-password"},
    )
    user.get("/api/auth/me")
    response = client.get("/api/auth/me", headers={"Authorization": f"Bearer {other}"})
    assert response.status_code == 401
    assert login(client, user.email).status_code == 401
    assert login(client, user.email, "new-password").status_code == 200


def test_tokens_issued_by_the_previous_version_stay_valid(client, sign_up):
    """2.x 的 token 沒有 sid；升級後端不應該讓所有人被登出。"""
    settings = get_settings()
    user = sign_up()
    old_token = jwt.encode(
        {"sub": str(user.id), "exp": utcnow() + timedelta(hours=1)}, settings.SECRET_KEY, "HS256"
    )
    response = client.get("/api/auth/me", headers={"Authorization": f"Bearer {old_token}"})
    assert response.status_code == 200


def _token(**claims):
    return jwt.encode(claims, get_settings().SECRET_KEY, "HS256")


@pytest.mark.parametrize(
    "header",
    [
        None,
        "Bearer not-a-token",
        lambda: f"Bearer {_token(sub='1', exp=utcnow() - timedelta(minutes=1))}",
        lambda: f"Bearer {_token(sub='1')}",
        lambda: f"Bearer {_token(sub='abc', exp=utcnow() + timedelta(minutes=1))}",
        lambda: "Bearer " + jwt.encode({"sub": "1", "exp": utcnow() + timedelta(1)}, "", "none"),
    ],
)
def test_invalid_credentials_are_rejected(client, sign_up, header):
    sign_up()
    value = header() if callable(header) else header
    headers = {"Authorization": value} if value else {}
    assert client.get("/api/auth/me", headers=headers).status_code == 401


def test_guessing_a_password_is_throttled(client, sign_up):
    user = sign_up()
    for _ in range(10):
        assert login(client, user.email, "wrong-password").status_code == 401
    blocked = login(client, user.email)
    assert blocked.status_code == 429
    assert int(blocked.headers["Retry-After"]) > 0
    # 只鎖這個帳號，不影響同一個網路下的其他人。
    assert login(client, sign_up().email).status_code == 200


def test_profile_can_be_updated_but_not_emptied(sign_up):
    user = sign_up()
    assert user.put("/api/auth/me", {"bio": "寫字的人"})["bio"] == "寫字的人"
    user.put("/api/auth/me", {"nickname": " "}, expect=422)
    assert user.get("/api/auth/me")["nickname"] == user.nickname


def test_stats_count_everything_not_just_the_first_page(sign_up):
    user = sign_up()
    for index in range(23):
        user.write(f"第 {index} 篇", publish=index == 0)
    user.post("/api/inspirations/", {"object_or_event": "雨"})
    stats = user.get("/api/auth/me/stats")
    assert stats == {
        "works": 23,
        "published_works": 1,
        "cycles": 0,
        "inspirations": 1,
        "bookmarks": 0,
    }


def test_deleting_an_account_removes_content_and_hands_over_groups(db, sign_up):
    owner, member = sign_up("建立者"), sign_up("成員")
    owner.befriend(member)
    shared = owner.post("/api/groups/", {"name": "夜讀會"})
    member.post("/api/groups/join", {"invite_code": shared["invite_code"]})
    owner.post("/api/groups/", {"name": "只有我"})
    work = owner.write(publish=True)
    member.post("/api/responses/", {"work_id": work, "content": "喜歡"})
    member_work = member.write("成員的文章")
    member.post("/api/shares/", {"work_id": member_work, "target_type": "friend"})

    owner.post("/api/auth/me/delete", {"password": "wrong-password"}, expect=400)
    owner.post("/api/auth/me/delete", {"password": "correct-horse"}, expect=204)

    owner.get("/api/auth/me", expect=401)
    assert db.scalars(select(User.id)).all() == [member.id]
    assert db.scalars(select(LiteraryWork.id)).all() == [member_work]
    assert db.scalars(select(WorkShare.id)).all() == []
    group = db.scalars(select(Group)).one()
    assert (group.id, group.owner_id) == (shared["id"], member.id)
    assert db.scalars(select(GroupMember.role)).all() == ["owner"]
