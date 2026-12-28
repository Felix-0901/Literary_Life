# /// script
# requires-python = ">=3.12"
# dependencies = ["fonttools>=4.60", "brotli>=1.1"]
# ///
"""產生隨 App 附上的字型子集。

    uv run tool/build_fonts.py

- 襯線體（Noto Serif TC）：Big5 常用字 5,401 字，加上標點、拉丁字母與介面用字。
  手機使用 assets/fonts/*.ttf，網頁使用 web/fonts/*.woff2。
- 黑體（Noto Sans TC）：只含介面用字，僅網頁使用。手機以系統字型顯示介面文字。

介面新增了平常少用的字時才需要重跑；沒有重跑也不會缺字，只是該字會用備用字型顯示。
"""

import hashlib
import urllib.request
from io import BytesIO
from pathlib import Path

from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

APP = Path(__file__).resolve().parent.parent
REPO = APP.parent

# 固定版本並核對雜湊，重跑時才會得到相同的結果。
COMMIT = "d50d12f162efc7bde4ce60f64b03949c56c9f317"
SOURCES = {
    "serif": ("ofl/notoseriftc/NotoSerifTC%5Bwght%5D.ttf", "0077e18f57c6908f4a000969880940bdb0dad057c0e8d98b49dc364c3d1b09c6"),
    "sans": ("ofl/notosanstc/NotoSansTC%5Bwght%5D.ttf", "864727d210d54f2537bbe23b3a839436c3992af72de9322af5270897246bd44f"),
}
WEIGHTS = (400, 600)

PUNCTUATION = "·–—‘’“”…、。〈〉《》「」『』【】〔〕（），．：；？！・～　％＃＆＋－／｜①②③"


def download(name: str) -> bytes:
    path, expected = SOURCES[name]
    url = f"https://raw.githubusercontent.com/google/fonts/{COMMIT}/{path}"
    with urllib.request.urlopen(url) as response:  # noqa: S310
        data = response.read()
    if (actual := hashlib.sha256(data).hexdigest()) != expected:
        raise SystemExit(f"{url} 的雜湊不符：{actual}")
    return data


def common_characters() -> set[str]:
    """Big5 第一字面：教育部常用國字與常見字，共 5,401 字。"""
    characters = set()
    for high in range(0xA4, 0xC7):
        for low in (*range(0x40, 0x7F), *range(0xA1, 0xFF)):
            if high == 0xC6 and low > 0x7E:
                break
            characters.add(bytes([high, low]).decode("big5"))
    return characters


def interface_characters() -> set[str]:
    """出現在 App 原始碼、後端訊息與內建句子裡的所有字。"""
    files = [
        *(APP / "lib").rglob("*.dart"),
        *(REPO / "literary_life_backend/app").rglob("*.py"),
        REPO / "literary_life_backend/app/data/quotes.json",
    ]
    return set("".join(file.read_text(encoding="utf-8") for file in files))


def build(source: bytes, weight: int, text: set[str], *targets: Path) -> None:
    font = instancer.instantiateVariableFont(TTFont(BytesIO(source)), {"wght": weight})
    options = subset.Options(
        layout_features=["kern", "locl", "palt", "halt"],
        hinting=False,
        notdef_outline=True,
        drop_tables=["DSIG", "BASE"],
    )
    subsetter = subset.Subsetter(options)
    subsetter.populate(text="".join(text))
    subsetter.subset(font)
    for target in targets:
        font.flavor = "woff2" if target.suffix == ".woff2" else None
        target.parent.mkdir(parents=True, exist_ok=True)
        font.save(target)
        print(f"{target.relative_to(APP)}  {target.stat().st_size // 1024} KB")


def main() -> None:
    basic = set(map(chr, range(0x20, 0x7F))) | set(PUNCTUATION)
    interface = {char for char in interface_characters() if char.isprintable()} | basic
    serif, sans = download("serif"), download("sans")
    print(f"介面用字 {len(interface)} 個")
    for weight in WEIGHTS:
        build(
            serif,
            weight,
            common_characters() | interface,
            APP / f"assets/fonts/serif-{weight}.ttf",
            APP / f"web/fonts/serif-{weight}.woff2",
        )
        build(sans, weight, interface, APP / f"web/fonts/sans-{weight}.woff2")


if __name__ == "__main__":
    main()
