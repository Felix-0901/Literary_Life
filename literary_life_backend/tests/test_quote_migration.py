from sqlalchemy import text

from alembic import command
from tests.conftest import alembic_config

BEFORE = "20261228_0007"


INSERT_QUOTE = text(
    "INSERT INTO quotes (content, author, source, category)"
    " VALUES (:content, :author, '', :category)"
)


def upgrade_with_quotes(scratch, scratch_url, *quotes: tuple[str, str, str]) -> dict[str, str]:
    config = alembic_config(scratch_url)
    command.upgrade(config, BEFORE)
    with scratch.begin() as connection:
        for content, author, category in quotes:
            connection.execute(
                INSERT_QUOTE, {"content": content, "author": author, "category": category}
            )
    command.upgrade(config, "head")
    with scratch.connect() as connection:
        return {row.content: row.author for row in connection.execute(text("SELECT * FROM quotes"))}


def test_only_untouched_built_in_quotes_are_replaced(scratch, scratch_url):
    quotes = upgrade_with_quotes(
        scratch,
        scratch_url,
        ("生活不是我們活過的日子，而是我們記住的日子。", "乃寒", "文學"),
        ("生活就像海洋，只有意志堅強的人才能到達彼岸。", "馬克思", "勵志"),
        ("我們用文字，把平凡的日子釀成詩。", "拾字日常", "文學"),
        ("但願人長久，千里共嬋娟。", "東坡", "自訂"),
    )
    assert "生活不是我們活過的日子，而是我們記住的日子。" not in quotes
    # 分類被管理者改過，不再與內建值完全相同，因此保留。
    assert quotes["生活就像海洋，只有意志堅強的人才能到達彼岸。"] == "馬克思"
    assert quotes["我們用文字，把平凡的日子釀成詩。"] == "拾字日常"
    # 管理者已經有同一句時不重複加入，也不改寫他的版本。
    assert quotes["但願人長久，千里共嬋娟。"] == "東坡"
    assert quotes["行到水窮處，坐看雲起時。"] == "王維"


def test_a_curated_collection_is_left_alone(scratch, scratch_url):
    quotes = upgrade_with_quotes(scratch, scratch_url, ("自訂", "編輯", "文學"))
    assert quotes == {"自訂": "編輯"}


def test_an_empty_table_stays_empty_for_the_startup_seed(scratch, scratch_url):
    assert upgrade_with_quotes(scratch, scratch_url) == {}
