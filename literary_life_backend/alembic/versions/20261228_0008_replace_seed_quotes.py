"""replace misattributed seed quotes

Revision ID: 20261228_0008
Revises: 20261228_0007
Create Date: 2026-12-28 00:00:01

2.x 內建的句子有些作者或出處是錯的、查不到來源，甚至有亂碼（例如「乃寒」、
《乃至歸途》，以及掛名馬克思的句子）。這裡只移除「內容、作者、出處、分類」
四個欄位都與當時內建值完全相同的列；管理者自行新增或修改過的句子都不會動到。

只有真的移除了舊句子，才會補上 app/data/quotes.json 的新句子。
全新的資料庫在這個時間點還沒有任何句子，會由應用程式啟動時放入。
"""

import json
from pathlib import Path

import sqlalchemy as sa

from alembic import op

revision = "20261228_0008"
down_revision = "20261228_0007"
branch_labels = None
depends_on = None

# 2.x 內建清單中，「拾字日常」自己的句子與笛卡兒《方法論》出處無誤，予以保留。
MISATTRIBUTED = [
    ("生活不是我們活過的日子，而是我們記住的日子。", "乃寒", "", "文學"),
    ("在一切聲音消失之後，文字仍然存在。", "卡爾維諾", "《如果在冬夜，一個旅人》", "文學"),
    ("寫作是一種旅行，不需要地圖。", "娥蘇拉·乃 京恩", "", "文學"),
    ("每一個不曾起舞的日子，都是對生命的辜負。", "尼采", "", "哲學"),
    ("文學使人看見水中的魚，而不只是水面。", "契訶夫", "", "文學"),
    ("一個人只要有了足夠的內在之光, 就不怕外在的黑暗。", "赫曼·赫塞", "《乃至歸途》", "文學"),
    ("生命從來不曾離開過孤獨而獨立存在。", "村上春樹", "", "文學"),
    (
        "真正的發現之旅，不在於尋找新風景，而在於擁有新眼光。",
        "馬塞爾·普魯斯特",
        "《追憶似水年華》",
        "文學",
    ),
    ("世界上任何書籍都不能帶給你好運，但它們能讓你悄悄成為你自己。", "赫曼·赫塞", "", "文學"),
    ("把每天當成最後一天來過, 總有一天你會發現自己是對的。", "史蒂夫·賈伯斯", "", "人生"),
    ("我們走得太快了，是時候停下來，等一等靈魂。", "不詳", "", "生活"),
    ("如果你給我的與給別人的一樣, 那我就不要了。", "三毛", "", "文學"),
    ("時間會刺破青春的表面，會在美人的額上掘深深的溝渠。", "莎士比亞", "", "文學"),
    ("生活就像海洋，只有意志堅強的人才能到達彼岸。", "馬克思", "", "哲學"),
    ("人的一切痛苦，本質上都是對自己無能的憤怒。", "王小波", "", "文學"),
]

QUOTES_FILE = Path(__file__).resolve().parents[2] / "app" / "data" / "quotes.json"

quotes = sa.table(
    "quotes",
    sa.column("content", sa.String),
    sa.column("author", sa.String),
    sa.column("source", sa.String),
    sa.column("category", sa.String),
)


def upgrade() -> None:
    connection = op.get_bind()
    removed = connection.execute(
        sa.delete(quotes).where(
            sa.tuple_(quotes.c.content, quotes.c.author, quotes.c.source, quotes.c.category).in_(
                MISATTRIBUTED
            )
        )
    ).rowcount
    if not removed:
        return
    existing = set(connection.scalars(sa.select(quotes.c.content)))
    additions = [
        quote
        for quote in json.loads(QUOTES_FILE.read_text(encoding="utf-8"))
        if quote["content"] not in existing
    ]
    if additions:
        op.bulk_insert(quotes, additions)


def downgrade() -> None:
    """不還原錯誤的句子；新句子的結構與 2.x 相容，可以留著。"""
