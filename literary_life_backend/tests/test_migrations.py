from sqlalchemy import text

from alembic import command
from tests.conftest import alembic_config


def test_models_match_the_migrated_schema():
    command.check(alembic_config())


def test_upgrading_from_2_1_keeps_user_data(scratch, scratch_url):
    config = alembic_config(scratch_url)
    command.upgrade(config, "20260422_0006")
    with scratch.begin() as connection:
        connection.execute(
            text(
                """
                INSERT INTO users (id, nickname, email, password_hash, user_code) VALUES
                  (1, '甲', 'a@example.com', 'x', '000001'),
                  (2, '乙', 'b@example.com', 'x', '000002');
                INSERT INTO writing_cycles (id, user_id, start_date, end_date, status) VALUES
                  (1, 1, '2026-01-01', '2026-01-08', 'active'),
                  (2, 1, '2026-02-01', '2026-02-08', 'active');
                INSERT INTO groups (id, name, invite_code, owner_id)
                  VALUES (1, '群組', 'ABC123', 1);
                INSERT INTO group_members (id, group_id, user_id, role) VALUES
                  (1, 1, 1, 'owner'), (2, 1, 1, 'member'), (3, 1, 2, 'member');
                INSERT INTO friends (id, requester_id, addressee_id, status) VALUES
                  (1, 1, 2, 'pending'), (2, 2, 1, 'accepted');
                INSERT INTO literary_works (id, user_id, title, content, is_published, created_at)
                  VALUES (1, 1, '雨', '雨下得很慢。', true, NULL);
                INSERT INTO work_shares (id, work_id, target_type, target_id) VALUES
                  (1, 1, 'public', NULL), (2, 1, 'friend', 2);
                """
            )
        )

    command.upgrade(config, "head")

    with scratch.connect() as connection:

        def rows(sql):
            return [tuple(row) for row in connection.execute(text(sql))]

        assert rows("SELECT id FROM group_members ORDER BY id") == [(1,), (3,)]
        assert rows("SELECT id, status FROM friends") == [(2, "accepted")]
        assert rows("SELECT id, status FROM writing_cycles ORDER BY id") == [
            (1, "completed"),
            (2, "active"),
        ]
        assert rows("SELECT title, created_at IS NOT NULL FROM literary_works") == [("雨", True)]
        assert rows("SELECT id, shared_by_id FROM work_shares ORDER BY id") == [(1, 1), (2, None)]


def test_schema_can_be_rolled_back_to_2_1(scratch_url):
    config = alembic_config(scratch_url)
    command.upgrade(config, "head")
    command.downgrade(config, "20260422_0006")
    command.upgrade(config, "head")
