import secrets
import string
import uuid
from dataclasses import dataclass
from datetime import timedelta

from sqlalchemy import and_, delete, func, or_, select, update
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.clock import utcnow
from app.core.config import get_settings
from app.core.errors import BadRequest, Unauthorized
from app.core.security import (
    AccessClaims,
    InvalidToken,
    burn_password_check,
    create_access_token,
    decode_access_token,
    generate_refresh_token,
    hash_password,
    hash_refresh_token,
    verify_password,
)
from app.models import (
    AuthSession,
    Group,
    GroupMember,
    InspirationLog,
    LiteraryWork,
    User,
    WorkBookmark,
    WorkShare,
    WritingCycle,
)
from app.schemas.auth import ProfileStats

# 換發後的回應可能在行動網路上遺失，App 會拿同一個 refresh token 重試。
# 在這段時間內視為重試；超過才視為 token 外流並撤銷整個工作階段。
REFRESH_RETRY_GRACE = timedelta(seconds=60)


@dataclass(frozen=True, slots=True)
class IssuedTokens:
    access_token: str
    expires_in: int
    refresh_token: str | None


def authenticate_token(db: Session, token: str) -> tuple[User, AccessClaims]:
    try:
        claims = decode_access_token(token)
    except InvalidToken as error:
        raise Unauthorized from error

    query = select(User).where(User.id == claims.user_id)
    if claims.session_id is not None:
        query = query.join(
            AuthSession,
            and_(AuthSession.user_id == User.id, AuthSession.id == claims.session_id),
        ).where(AuthSession.revoked_at.is_(None))
    user = db.scalar(query)
    if user is None:
        raise Unauthorized
    return user, claims


def _new_user_code() -> str:
    return "".join(secrets.choice(string.digits) for _ in range(6))


def register(db: Session, *, nickname: str, email: str, password: str) -> User:
    email = email.lower()
    if db.scalar(select(User.id).where(func.lower(User.email) == email).limit(1)) is not None:
        raise BadRequest("此 Email 已被註冊")

    password_hash = hash_password(password)
    for _ in range(20):
        user = User(
            nickname=nickname, email=email, password_hash=password_hash, user_code=_new_user_code()
        )
        try:
            with db.begin_nested():
                db.add(user)
        except IntegrityError:
            # 撞到 user_code 就換一組；若是同一個 email 同時註冊兩次，則回報已被註冊。
            if db.scalar(select(User.id).where(User.email == email)) is not None:
                raise BadRequest("此 Email 已被註冊") from None
            continue
        db.commit()
        return user
    raise RuntimeError("無法產生不重複的使用者編號")


def login(db: Session, *, email: str, password: str) -> User:
    # 2.x 註冊時沒有統一大小寫：先比對完全相同的 email，再接受只有大小寫不同的帳號。
    candidates = db.scalars(
        select(User)
        .where(func.lower(User.email) == email.lower())
        .order_by((User.email == email).desc(), User.id)
        .limit(3)
    ).all()
    if not candidates:
        burn_password_check(password)
    for user in candidates:
        check = verify_password(password, user.password_hash)
        if check.valid:
            if check.needs_rehash:
                user.password_hash = hash_password(password)
                db.commit()
            return user
    raise Unauthorized("帳號或密碼錯誤")


def start_session(
    db: Session, user: User, *, issue_refresh_token: bool, user_agent: str
) -> IssuedTokens:
    settings = get_settings()
    now = utcnow()
    db.execute(
        delete(AuthSession).where(AuthSession.user_id == user.id, AuthSession.expires_at < now)
    )

    session = AuthSession(id=uuid.uuid4().hex, user_id=user.id, user_agent=user_agent[:200])
    refresh_token: str | None = None
    if issue_refresh_token:
        access_lifetime = timedelta(minutes=settings.SESSION_ACCESS_TOKEN_EXPIRE_MINUTES)
        refresh_token = generate_refresh_token()
        session.refresh_token_hash = hash_refresh_token(refresh_token)
        session.rotated_at = now
        session.expires_at = now + timedelta(days=settings.REFRESH_TOKEN_EXPIRE_DAYS)
    else:
        access_lifetime = timedelta(minutes=settings.ACCESS_TOKEN_EXPIRE_MINUTES)
        session.expires_at = now + access_lifetime
    db.add(session)
    db.commit()
    return IssuedTokens(
        access_token=create_access_token(user.id, session_id=session.id, lifetime=access_lifetime),
        expires_in=int(access_lifetime.total_seconds()),
        refresh_token=refresh_token,
    )


def refresh_session(db: Session, refresh_token: str) -> tuple[User, IssuedTokens]:
    settings = get_settings()
    now = utcnow()
    token_hash = hash_refresh_token(refresh_token)
    session = db.scalar(
        select(AuthSession)
        .where(
            or_(
                AuthSession.refresh_token_hash == token_hash,
                AuthSession.previous_token_hash == token_hash,
            )
        )
        .with_for_update()
    )
    if session is None or session.revoked_at is not None or session.expires_at <= now:
        raise Unauthorized

    if session.refresh_token_hash != token_hash:
        rotated_at = session.rotated_at or session.created_at
        if now - rotated_at > REFRESH_RETRY_GRACE:
            session.revoked_at = now
            db.commit()
            raise Unauthorized

    user = db.get_one(User, session.user_id)
    new_token = generate_refresh_token()
    session.previous_token_hash = token_hash
    session.refresh_token_hash = hash_refresh_token(new_token)
    session.rotated_at = now
    session.expires_at = now + timedelta(days=settings.REFRESH_TOKEN_EXPIRE_DAYS)
    db.commit()

    lifetime = timedelta(minutes=settings.SESSION_ACCESS_TOKEN_EXPIRE_MINUTES)
    return user, IssuedTokens(
        access_token=create_access_token(user.id, session_id=session.id, lifetime=lifetime),
        expires_in=int(lifetime.total_seconds()),
        refresh_token=new_token,
    )


def revoke_sessions(
    db: Session, user_id: int, *, only: str | None = None, keep: str | None = None
) -> None:
    query = update(AuthSession).where(
        AuthSession.user_id == user_id, AuthSession.revoked_at.is_(None)
    )
    if only is not None:
        query = query.where(AuthSession.id == only)
    if keep is not None:
        query = query.where(AuthSession.id != keep)
    db.execute(query.values(revoked_at=utcnow()))


def change_password(
    db: Session, user: User, *, current_password: str, new_password: str, session_id: str | None
) -> None:
    if not verify_password(current_password, user.password_hash).valid:
        raise BadRequest("目前的密碼不正確")
    user.password_hash = hash_password(new_password)
    # 其他裝置全部登出，目前這台保留。
    revoke_sessions(db, user.id, keep=session_id)
    db.commit()


def profile_stats(db: Session, user_id: int) -> ProfileStats:
    works = select(func.count(LiteraryWork.id)).where(LiteraryWork.user_id == user_id)
    counts = (
        works,
        works.where(LiteraryWork.is_published),
        select(func.count(WritingCycle.id)).where(WritingCycle.user_id == user_id),
        select(func.count(InspirationLog.id)).where(InspirationLog.user_id == user_id),
        select(func.count(WorkBookmark.id)).where(WorkBookmark.user_id == user_id),
    )
    row = db.execute(select(*(count.scalar_subquery() for count in counts))).one()
    return ProfileStats(
        works=row[0], published_works=row[1], cycles=row[2], inspirations=row[3], bookmarks=row[4]
    )


def delete_account(db: Session, user: User, *, password: str) -> None:
    """刪除帳號與其所有內容；自己建立的群組會移交給最早加入的成員，沒有其他成員則一併刪除。"""
    if not verify_password(password, user.password_hash).valid:
        raise BadRequest("密碼不正確")

    for group in db.scalars(select(Group).where(Group.owner_id == user.id)).all():
        successor = db.scalar(
            select(GroupMember)
            .where(GroupMember.group_id == group.id, GroupMember.user_id != user.id)
            .order_by(GroupMember.created_at, GroupMember.id)
            .limit(1)
        )
        if successor is None:
            db.execute(
                delete(WorkShare).where(
                    WorkShare.target_type == "group", WorkShare.target_id == group.id
                )
            )
            db.delete(group)
        else:
            group.owner_id = successor.user_id
            successor.role = "owner"

    db.execute(
        delete(WorkShare).where(WorkShare.target_type == "friend", WorkShare.target_id == user.id)
    )
    db.flush()
    # 其餘資料由外鍵的 ON DELETE CASCADE 處理。
    db.delete(user)
    db.commit()
