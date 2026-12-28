"""login sessions, bookmarks, favorites, and database-enforced integrity

Revision ID: 20261228_0007
Revises: 20260422_0006
Create Date: 2026-12-28 00:00:00

這個遷移會處理既有資料中「語意上重複」的列，才能加上唯一性限制：
  - group_members：同一群組、同一使用者重複加入時，保留最早的一列
  - friends：同一對使用者有多列時，優先保留已接受的關係，其次保留最早的一列
  - writing_cycles：同一人有多個進行中的週期時，保留最新的，其餘標記為已完成（不刪除）
2.x 沒有資料庫層級的限制，只有在請求同時送達時才可能出現這些重複。
"""

import sqlalchemy as sa

from alembic import op

revision = "20261228_0007"
down_revision = "20260422_0006"
branch_labels = None
depends_on = None

# (資料表, 欄位, 參照資料表, 舊限制名稱, ON DELETE)
FOREIGN_KEYS = [
    ("writing_cycles", "user_id", "users", "writing_cycles_user_id_fkey", "CASCADE"),
    ("inspiration_logs", "user_id", "users", "inspiration_logs_user_id_fkey", "CASCADE"),
    (
        "inspiration_logs",
        "cycle_id",
        "writing_cycles",
        "inspiration_logs_cycle_id_fkey",
        "SET NULL",
    ),
    ("literary_works", "user_id", "users", "literary_works_user_id_fkey", "CASCADE"),
    ("literary_works", "cycle_id", "writing_cycles", "literary_works_cycle_id_fkey", "SET NULL"),
    (
        "literary_works",
        "completed_cycle_id",
        "writing_cycles",
        "literary_works_completed_cycle_id_fkey",
        "SET NULL",
    ),
    ("friends", "requester_id", "users", "friends_requester_id_fkey", "CASCADE"),
    ("friends", "addressee_id", "users", "friends_addressee_id_fkey", "CASCADE"),
    ("group_members", "group_id", "groups", "group_members_group_id_fkey", "CASCADE"),
    ("group_members", "user_id", "users", "group_members_user_id_fkey", "CASCADE"),
    ("work_shares", "work_id", "literary_works", "work_shares_work_id_fkey", "CASCADE"),
    ("responses", "work_id", "literary_works", "responses_work_id_fkey", "CASCADE"),
    ("responses", "user_id", "users", "responses_user_id_fkey", "CASCADE"),
    ("notifications", "user_id", "users", "notifications_user_id_fkey", "CASCADE"),
    (
        "notifications",
        "related_work_id",
        "literary_works",
        "fk_notifications_related_work_id_literary_works",
        "CASCADE",
    ),
]

TABLES_WITH_CREATED_AT = [
    "announcements",
    "friends",
    "group_members",
    "groups",
    "inspiration_logs",
    "literary_works",
    "maintenance_configs",
    "notifications",
    "quotes",
    "responses",
    "users",
    "work_inspiration_links",
    "work_shares",
    "writing_cycles",
]

# 主鍵本身就有唯一索引，這些 ix_<table>_id 是多餘的。
REDUNDANT_INDEX_TABLES = TABLES_WITH_CREATED_AT


def _require_timestamp(table: str, column: str) -> None:
    op.execute(f"UPDATE {table} SET {column} = now() WHERE {column} IS NULL")  # noqa: S608
    op.alter_column(table, column, nullable=False)


def upgrade() -> None:
    # ── 新資料表 ──
    op.create_table(
        "auth_sessions",
        sa.Column("id", sa.String(32), primary_key=True),
        sa.Column(
            "user_id", sa.Integer(), sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False
        ),
        sa.Column("refresh_token_hash", sa.String(64), unique=True),
        sa.Column("previous_token_hash", sa.String(64)),
        sa.Column("rotated_at", sa.DateTime(timezone=True)),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("revoked_at", sa.DateTime(timezone=True)),
        sa.Column("user_agent", sa.String(200), nullable=False, server_default=""),
        sa.Column(
            "created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()
        ),
    )
    op.create_index("ix_auth_sessions_user_id", "auth_sessions", ["user_id"])
    op.create_index(
        "ix_auth_sessions_previous_token_hash", "auth_sessions", ["previous_token_hash"]
    )

    op.create_table(
        "work_bookmarks",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column(
            "user_id", sa.Integer(), sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False
        ),
        sa.Column(
            "work_id",
            sa.Integer(),
            sa.ForeignKey("literary_works.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column(
            "created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()
        ),
        sa.UniqueConstraint("user_id", "work_id", name="uq_work_bookmarks"),
    )
    op.create_index("ix_work_bookmarks_user_id", "work_bookmarks", ["user_id"])
    op.create_index("ix_work_bookmarks_work_id", "work_bookmarks", ["work_id"])

    op.create_table(
        "quote_favorites",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column(
            "user_id", sa.Integer(), sa.ForeignKey("users.id", ondelete="CASCADE"), nullable=False
        ),
        sa.Column(
            "quote_id",
            sa.Integer(),
            sa.ForeignKey("quotes.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column(
            "created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()
        ),
        sa.UniqueConstraint("user_id", "quote_id", name="uq_quote_favorites"),
    )
    op.create_index("ix_quote_favorites_user_id", "quote_favorites", ["user_id"])
    op.create_index("ix_quote_favorites_quote_id", "quote_favorites", ["quote_id"])

    # ── 分享者：公開分享一定是作者發布的，可以回填；好友與群組分享無從得知，保持 NULL ──
    op.add_column(
        "work_shares",
        sa.Column("shared_by_id", sa.Integer(), sa.ForeignKey("users.id", ondelete="CASCADE")),
    )
    op.create_index("ix_work_shares_shared_by_id", "work_shares", ["shared_by_id"])
    op.execute(
        "UPDATE work_shares SET shared_by_id = w.user_id FROM literary_works w "
        "WHERE w.id = work_shares.work_id AND work_shares.target_type = 'public'"
    )

    # ── 刪除行為交給資料庫 ──
    for table, column, target, name, on_delete in FOREIGN_KEYS:
        op.drop_constraint(name, table, type_="foreignkey")
        op.create_foreign_key(name, table, target, [column], ["id"], ondelete=on_delete)

    # ── 時間欄位一律有值 ──
    for table in TABLES_WITH_CREATED_AT:
        _require_timestamp(table, "created_at")
    for table in ("announcements", "literary_works", "maintenance_configs"):
        _require_timestamp(table, "updated_at")
    _require_timestamp("inspiration_logs", "event_time")

    # ── 唯一性 ──
    op.execute(
        "DELETE FROM group_members a USING group_members b "
        "WHERE a.group_id = b.group_id AND a.user_id = b.user_id AND a.id > b.id"
    )
    op.create_unique_constraint("uq_group_members", "group_members", ["group_id", "user_id"])

    op.execute(
        """
        DELETE FROM friends WHERE id IN (
            SELECT id FROM (
                SELECT id, row_number() OVER (
                    PARTITION BY least(requester_id, addressee_id),
                                 greatest(requester_id, addressee_id)
                    ORDER BY (status = 'accepted') DESC, id
                ) AS position
                FROM friends
            ) ranked WHERE position > 1
        )
        """
    )
    op.create_index(
        "uq_friends_pair",
        "friends",
        [
            sa.text("least(requester_id, addressee_id)"),
            sa.text("greatest(requester_id, addressee_id)"),
        ],
        unique=True,
    )

    op.execute(
        """
        UPDATE writing_cycles SET status = 'completed'
        WHERE status = 'active' AND id NOT IN (
            SELECT max(id) FROM writing_cycles WHERE status = 'active' GROUP BY user_id
        )
        """
    )
    op.create_index(
        "uq_writing_cycles_active_per_user",
        "writing_cycles",
        ["user_id"],
        unique=True,
        postgresql_where=sa.text("status = 'active'"),
    )

    # ── 依實際查詢建立的索引 ──
    op.create_index("ix_users_email_lower", "users", [sa.text("lower(email)")])
    op.create_index("ix_work_shares_target", "work_shares", ["target_type", "target_id"])
    op.create_index(
        "ix_inspiration_logs_user_id_event_time", "inspiration_logs", ["user_id", "event_time"]
    )
    op.create_index(
        "ix_literary_works_user_id_created_at", "literary_works", ["user_id", "created_at"]
    )
    op.create_index(
        "ix_literary_works_published_created_at",
        "literary_works",
        ["created_at"],
        postgresql_where=sa.text("is_published"),
    )
    op.create_index(
        "ix_notifications_user_id_created_at", "notifications", ["user_id", "created_at"]
    )
    op.create_index(
        "ix_notifications_unread",
        "notifications",
        ["user_id"],
        postgresql_where=sa.text("NOT is_read"),
    )
    for table in REDUNDANT_INDEX_TABLES:
        op.drop_index(f"ix_{table}_id", table_name=table)


def downgrade() -> None:
    for table in REDUNDANT_INDEX_TABLES:
        op.create_index(f"ix_{table}_id", table, ["id"])
    op.drop_index("ix_notifications_unread", table_name="notifications")
    op.drop_index("ix_notifications_user_id_created_at", table_name="notifications")
    op.drop_index("ix_literary_works_published_created_at", table_name="literary_works")
    op.drop_index("ix_literary_works_user_id_created_at", table_name="literary_works")
    op.drop_index("ix_inspiration_logs_user_id_event_time", table_name="inspiration_logs")
    op.drop_index("ix_work_shares_target", table_name="work_shares")
    op.drop_index("ix_users_email_lower", table_name="users")
    op.drop_index("uq_writing_cycles_active_per_user", table_name="writing_cycles")
    op.drop_index("uq_friends_pair", table_name="friends")
    op.drop_constraint("uq_group_members", "group_members", type_="unique")

    op.alter_column("inspiration_logs", "event_time", nullable=True)
    for table in ("announcements", "literary_works", "maintenance_configs"):
        op.alter_column(table, "updated_at", nullable=True)
    for table in TABLES_WITH_CREATED_AT:
        op.alter_column(table, "created_at", nullable=True)

    for table, column, target, name, _ in FOREIGN_KEYS:
        op.drop_constraint(name, table, type_="foreignkey")
        op.create_foreign_key(name, table, target, [column], ["id"])

    op.drop_index("ix_work_shares_shared_by_id", table_name="work_shares")
    op.drop_column("work_shares", "shared_by_id")
    op.drop_table("quote_favorites")
    op.drop_table("work_bookmarks")
    op.drop_table("auth_sessions")
