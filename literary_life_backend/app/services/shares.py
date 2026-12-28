from sqlalchemy import and_, func, or_, select
from sqlalchemy.orm import Session, aliased

from app.core.clock import utcnow
from app.core.errors import BadRequest, NotFound
from app.models import (
    Friend,
    Group,
    GroupMember,
    LiteraryWork,
    Notification,
    User,
    WorkShare,
)
from app.schemas.share import ShareCreate, ShareFeedItem
from app.services import works

Sharer = aliased(User)


def _friend_ids(db: Session, user_id: int) -> set[int]:
    rows = db.execute(
        select(Friend.requester_id, Friend.addressee_id).where(
            Friend.status == "accepted",
            or_(Friend.requester_id == user_id, Friend.addressee_id == user_id),
        )
    )
    return {addressee if requester == user_id else requester for requester, addressee in rows.all()}


def _group_names(db: Session, user_id: int) -> dict[int, str]:
    rows = db.execute(
        select(Group.id, Group.name)
        .join(GroupMember, GroupMember.group_id == Group.id)
        .where(GroupMember.user_id == user_id)
    )
    return {row.id: row.name for row in rows}


def _pick_targets(data: ShareCreate, allowed: set[int], not_allowed: str) -> list[int]:
    if data.target_ids:
        targets = list(dict.fromkeys(data.target_ids))
    elif data.target_id is not None:
        targets = [data.target_id]
    else:
        targets = sorted(allowed)
    if not set(targets) <= allowed:
        raise BadRequest(not_allowed)
    if not targets:
        raise BadRequest("沒有可分享的目標")
    return targets


def _notify(db: Session, work: LiteraryWork, bodies: dict[int, tuple[str, str]]) -> None:
    """通知收到分享的人。已經有一則未讀的同篇通知時不重複打擾。"""
    recipients = set(bodies) - {work.user_id}
    if not recipients:
        return
    already_notified = set(
        db.scalars(
            select(Notification.user_id).where(
                Notification.user_id.in_(recipients),
                Notification.type == "share",
                Notification.related_work_id == work.id,
                Notification.is_read.is_(False),
            )
        )
    )
    db.add_all(
        Notification(
            user_id=user_id,
            type="share",
            title=bodies[user_id][0],
            body=bodies[user_id][1],
            related_work_id=work.id,
        )
        for user_id in sorted(recipients - already_notified)
    )


def share_work(db: Session, user: User, data: ShareCreate) -> WorkShare:
    work = db.get(LiteraryWork, data.work_id)
    is_author = work is not None and work.user_id == user.id
    # 對非作者一律回 404，不透露未發布作品的存在。
    if work is None or not (is_author or work.is_published):
        raise NotFound("找不到此作品")

    message = data.message or ""
    if data.target_type == "public":
        if is_author:
            return works.publish_work(db, work, message=message)
        # 作品本來就公開；讀者再「公開分享」一次不應該把別人的作品重新推上社群頂端。
        existing = db.scalar(
            select(WorkShare)
            .where(WorkShare.work_id == work.id, WorkShare.target_type == "public")
            .limit(1)
        )
        if existing is None:
            raise BadRequest("這篇作品已經公開")
        return existing

    bodies: dict[int, tuple[str, str]] = {}
    if data.target_type == "friend":
        targets = _pick_targets(data, _friend_ids(db, user.id), "只能分享給你的好友")
        for friend_id in targets:
            bodies[friend_id] = ("收到文章分享", f"{user.nickname} 分享了「{work.title}」給你")
    else:
        group_names = _group_names(db, user.id)
        targets = _pick_targets(data, set(group_names), "只能分享到你已加入的群組")
        members = db.execute(
            select(GroupMember.group_id, GroupMember.user_id).where(
                GroupMember.group_id.in_(targets), GroupMember.user_id != user.id
            )
        )
        for group_id, member_id in members:
            bodies.setdefault(
                member_id,
                (
                    "群組有新文章分享",
                    f"{user.nickname} 在「{group_names[group_id]}」分享了「{work.title}」",
                ),
            )

    # 同一個人把同一篇分享給同一個對象，只更新時間，不堆疊重複的紀錄。
    previous = {
        share.target_id: share
        for share in db.scalars(
            select(WorkShare).where(
                WorkShare.work_id == work.id,
                WorkShare.target_type == data.target_type,
                WorkShare.target_id.in_(targets),
                WorkShare.shared_by_id == user.id,
            )
        )
    }
    shares = []
    for target_id in targets:
        share = previous.get(target_id)
        if share is None:
            share = WorkShare(
                work_id=work.id,
                target_type=data.target_type,
                target_id=target_id,
                shared_by_id=user.id,
            )
            db.add(share)
        share.message = message
        share.created_at = utcnow()
        shares.append(share)
    _notify(db, work, bodies)
    db.commit()
    return shares[0]


def shared_feed(
    db: Session, viewer_id: int, *, work_type: str | None, skip: int, limit: int
) -> list[ShareFeedItem]:
    """社群動態：公開作品，加上直接或透過群組分享給 viewer 的作品。

    同一篇作品可能有多筆分享，只取最新的一筆。去重在資料庫完成，
    分頁的筆數才會正確（2.x 先取 50 筆再去重，實際回傳常常少於 50）。
    """
    reachable = (
        select(
            WorkShare.id.label("share_id"),
            func.row_number()
            .over(
                partition_by=WorkShare.work_id,
                order_by=(WorkShare.created_at.desc(), WorkShare.id.desc()),
            )
            .label("rank"),
        )
        .join(LiteraryWork, LiteraryWork.id == WorkShare.work_id)
        .where(
            or_(
                and_(WorkShare.target_type == "public", LiteraryWork.is_published),
                and_(works.share_reaches(viewer_id), works.share_grants_access()),
            )
        )
    )
    if work_type is not None:
        reachable = reachable.where(LiteraryWork.work_type == work_type)
    latest = reachable.subquery()

    rows = db.execute(
        select(
            WorkShare,
            LiteraryWork,
            User.nickname,
            Sharer.nickname,
            works.response_count(),
            works.is_bookmarked_by(viewer_id),
        )
        .join(latest, and_(latest.c.share_id == WorkShare.id, latest.c.rank == 1))
        .join(LiteraryWork, LiteraryWork.id == WorkShare.work_id)
        .join(User, User.id == LiteraryWork.user_id)
        .outerjoin(Sharer, Sharer.id == WorkShare.shared_by_id)
        .order_by(WorkShare.created_at.desc(), WorkShare.id.desc())
        .offset(skip)
        .limit(limit)
    )
    return [
        ShareFeedItem(
            id=share.id,
            work_id=work.id,
            target_type=share.target_type,
            target_id=share.target_id,
            message=share.message,
            created_at=share.created_at,
            work_title=work.title,
            work_content=work.content,
            work_genre=work.genre,
            work_type=work.work_type,
            work_hashtags=work.hashtags,
            work_is_published=work.is_published,
            author_id=work.user_id,
            author_nickname=author_nickname,
            shared_by_nickname=sharer_nickname,
            response_count=responses,
            is_bookmarked=bookmarked,
        )
        for share, work, author_nickname, sharer_nickname, responses, bookmarked in rows
    ]
