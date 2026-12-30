"""The Hub catalog covers every shipped language and every UI string.

These checks run without the Blazium editor. They parse the CSV the same way
scripts/gdscript/locale.gd does, and they fail when a new UI string has no row.
"""

from __future__ import annotations

import re
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
CSV_PATH = ROOT / "localizations" / "messages.csv"
LANGS = [
    "en",
    "ja",
    "zh_CN",
    "ko",
    "ru",
    "uk",
    "es_MX",
    "es_ES",
    "pt_BR",
    "de",
    "fr",
    "pl",
    "zh_TW",
    "vi",
    "tl",
]
HEADER = ["key", *LANGS]
FONTS = [
    "localizations/fonts/NotoSans-latin.ttf",
    "localizations/fonts/NotoSans-ja.ttf",
    "localizations/fonts/NotoSans-ko.ttf",
    "localizations/fonts/NotoSans-zh_CN.ttf",
    "localizations/fonts/NotoSans-zh_TW.ttf",
]
SKIP_DIRS = {"tests", ".git", "localizations"}
SKIP_FILES = {
    "scenes/theme_preview.tscn",
    "scenes/views/blazium_button.tscn",
    "scripts/gdscript/demo_audit.gd",
    "scripts/gdscript/demo_tour.gd",
    "scripts/gdscript/demo_showcase.gd",
    "scripts/gdscript/hub_demo.gd",
}
NOT_KEYS = {
    "Blazium Hub",
    " Blazium Hub",
    "Blazium Games",
    "English",
    "Hello World",
    "Theme Preview",
    "vulkan",
    "opengl3",
    "d3d12",
    "neon",
    "--verbose",
    "Button",
    "CheckBox",
    "Label",
    "LineEdit",
    "OptionButton",
    "TextEdit",
    "HSlider",
    "ProgressBar",
    "SmallHeaderLabel",
    "\n",
    " ",
}
KEEP_TOKENS = (
    "blazium-cli.exe",
    "blazium-cli",
    "blazium.games",
    "blazium://",
    "project.godot",
    "project.blazium",
    ".github/workflows/blazium-publish.yml",
    ".blazium-build.yml",
    "SHA-256",
    "AppImage",
    ".deb",
    "macOS",
    "Android",
    "iOS",
    "Windows",
    "Linux",
    "PATH",
    "Blazium Hub",
    "Blazium Games",
    "Blazium",
    "OpenCode",
    "GitHub",
    ".NET",
)
SYSTEM = {
    "ja": "システム",
    "zh_CN": "跟随系统",
    "ko": "시스템",
    "ru": "Система",
    "uk": "Система",
    "es_MX": "Sistema",
    "es_ES": "Sistema",
    "pt_BR": "Sistema",
    "de": "System",
    "fr": "Système",
    "pl": "Systemowy",
    "zh_TW": "跟隨系統",
    "vi": "Hệ thống",
    "tl": "Sistema",
}
PLACEHOLDER = re.compile(r"\{(\d+)\}")


def _read_string(text: str, index: int) -> tuple[str, int]:
    assert text[index] == '"'
    index += 1
    chars: list[str] = []
    while index < len(text):
        if text[index] == "\\" and index + 1 < len(text):
            chars.append({"n": "\n", "t": "\t", "r": "\r", '"': '"', "\\": "\\"}.get(text[index + 1], text[index + 1]))
            index += 2
            continue
        if text[index] == '"':
            return "".join(chars), index + 1
        chars.append(text[index])
        index += 1
    raise AssertionError("unterminated string")


def _braces(template: str) -> str:
    out: list[str] = []
    number = 0
    index = 0
    while index < len(template):
        if template[index] == "%" and index + 1 < len(template):
            nxt = template[index + 1]
            if nxt == "%":
                out.append("%")
                index += 2
                continue
            if nxt in "sd":
                out.append("{%d}" % number)
                number += 1
                index += 2
                continue
        out.append(template[index])
        index += 1
    return "".join(out)


def _source_files():
    for path in ROOT.rglob("*"):
        if any(part in SKIP_DIRS or part.startswith(".") for part in path.parts):
            continue
        if path.suffix not in {".gd", ".tscn"}:
            continue
        relative = path.relative_to(ROOT).as_posix()
        if relative in SKIP_FILES:
            continue
        yield path


def _looks_ui(value: str) -> bool:
    if not value or value in NOT_KEYS:
        return False
    if value.startswith(("res://", "user://", "http://", "https://", "/", "$")):
        return False
    if "%s" in value or "%d" in value:
        return False
    if not re.search(r"[A-Za-z]", value):
        return False
    return True


def _strings_in(text: str):
    index = 0
    while index < len(text):
        if text[index] == "#":
            newline = text.find("\n", index)
            index = len(text) if newline < 0 else newline + 1
            continue
        if text[index] != '"':
            index += 1
            continue
        start = index
        literal, index = _read_string(text, index)
        yield start, literal


def _ui_keys() -> set[str]:
    found: set[str] = set()
    for path in _source_files():
        text = path.read_text(encoding="utf-8")
        for start, literal in _strings_in(text):
            window = text[max(0, start - 120):start]
            if re.search(r"Locale\.(?:say|text|render)\s*\(\s*$", window):
                if literal.strip():
                    found.add(literal)
                continue
            if re.search(r"Locale\.fmt\s*\(\s*$", window):
                found.add(_braces(literal))
                continue
            if re.search(r"HubText\.plural\s*\([^,\n]*,\s*$", window):
                found.add(literal)
                if not literal.endswith("s"):
                    found.add(literal + "s")
                continue
            assigned = re.search(
                r"(?:text|tooltip_text|placeholder_text|title|dialog_text|ok_button_text|cancel_button_text)\s*=\s*$",
                window,
            )
            if path.suffix == ".tscn" and assigned and _looks_ui(literal):
                found.add(literal)
                continue
            if path.suffix == ".gd" and re.search(
                r"(?:\.(?:text|placeholder_text|tooltip_text|dialog_text|ok_button_text|cancel_button_text|title)\s*=\s*|add_(?:item|check_item)\(\s*)$",
                window,
            ) and _looks_ui(literal):
                found.add(literal)
    found.update({
        "template", "templates", "project", "projects", "editor", "editors",
        "version", "versions", "article", "articles", "entry", "entries",
        "1 {0}", "{0} {1}",
    })
    found.update(_const_block_strings(ROOT / "scenes/views/data_collection_prompt.gd", "const INFO_TEXT", "@onready"))
    found.update(_filter_labels())
    found.update(_source_badges())
    return {key for key in found if key not in NOT_KEYS and key.strip() != ""}


def _const_block_strings(path: Path, start_mark: str, end_mark: str) -> set[str]:
    text = path.read_text(encoding="utf-8")
    start = text.find(start_mark)
    end = text.find(end_mark, start)
    block = text[start:end]
    return {literal for _, literal in _strings_in(block) if _looks_ui(literal)}


def _filter_labels() -> set[str]:
    text = (ROOT / "scripts/gdscript/news_view.gd").read_text(encoding="utf-8")
    found: set[str] = set()
    for line in text.splitlines():
        if "const FILTERS" not in line:
            continue
        for _, literal in _strings_in(line):
            if literal in {"Blazium Games"} or literal.islower():
                continue
            if _looks_ui(literal):
                found.add(literal)
    return found


def _source_badges() -> set[str]:
    text = (ROOT / "scripts/gdscript/news_card.gd").read_text(encoding="utf-8")
    start = text.find("static func source_label")
    end = text.find("\nfunc ", start)
    block = text[start:end]
    return {
        literal for _, literal in _strings_in(block)
        if literal != "Blazium Games" and not literal.islower() and _looks_ui(literal)
    }


def parse_catalog(raw: str) -> tuple[list[str], list[list[str]]]:
    """The CSV reader in scripts/gdscript/locale.gd. Rows keep duplicate keys visible."""
    raw = raw.removeprefix("\ufeff")
    grid: list[list[str]] = []
    row: list[str] = []
    cell: list[str] = []
    quoted = False
    index = 0
    while index < len(raw):
        ch = raw[index]
        if quoted:
            if ch == '"':
                if index + 1 < len(raw) and raw[index + 1] == '"':
                    cell.append('"')
                    index += 1
                else:
                    quoted = False
            else:
                cell.append(ch)
        elif ch == '"':
            quoted = True
        elif ch == ",":
            row.append("".join(cell))
            cell = []
        elif ch == "\n":
            row.append("".join(cell))
            cell = []
            if len(row) > 1 or (len(row) == 1 and row[0] != ""):
                grid.append(row)
            row = []
        elif ch != "\r":
            cell.append(ch)
        index += 1
    if cell or row:
        row.append("".join(cell))
        if len(row) > 1 or (len(row) == 1 and row[0] != ""):
            grid.append(row)
    if not grid:
        return [], []
    return grid[0], grid[1:]


def load_rows() -> dict[str, dict[str, str]]:
    header, grid = parse_catalog(CSV_PATH.read_text(encoding="utf-8"))
    assert header == HEADER, header
    rows: dict[str, dict[str, str]] = {}
    seen: set[str] = set()
    duplicates: list[str] = []
    for line in grid:
        key = line[0]
        if key in seen:
            duplicates.append(key)
        seen.add(key)
        entry = {}
        for column, name in enumerate(header):
            entry[name] = line[column] if column < len(line) else ""
        rows[key] = entry
    assert duplicates == [], duplicates[:8]
    return rows


def test_catalog_has_every_language_and_no_blank_cells():
    rows = load_rows()
    assert rows, "messages.csv has no strings"
    for key, entry in rows.items():
        assert entry["en"] == key, key
        assert entry["key"] == key
        for lang in LANGS:
            value = entry[lang]
            assert value != "", f"{lang} is empty for {key!r}"
            assert set(PLACEHOLDER.findall(value)) == set(PLACEHOLDER.findall(key)), f"{lang} placeholders for {key!r}"
            if key.startswith(" "):
                assert value.startswith((" ", "\u3000")), f"{lang} dropped the leading space on {key!r}"
            if key.endswith(" ") and not key.endswith("\n"):
                assert value.endswith((" ", "\u3000")), f"{lang} dropped the trailing space on {key!r}"
            if key.startswith("\n"):
                assert value.startswith("\n"), f"{lang} dropped the leading newline on {key!r}"
            for token in KEEP_TOKENS:
                if token in key:
                    assert token in value, f"{lang} changed {token} in {key!r}"


def test_system_language_names_and_regional_wording():
    rows = load_rows()
    system = rows["System"]
    for lang, expected in SYSTEM.items():
        assert system[lang] == expected
    assert rows["Settings"]["zh_CN"] == "设置"
    assert rows["Settings"]["zh_TW"] == "設定"
    assert rows["Settings"]["ja"] == "設定"
    assert rows["Projects"]["uk"] == "Проєкти"
    assert "проект" not in rows["Projects"]["uk"]
    computers = [key for key in rows if re.search(r"\bcomputers?\b", key, re.I)]
    files = [key for key in rows if re.search(r"\bfiles?\b", key, re.I)]
    addressed = [key for key in rows if re.search(r"\b[Yy]ou\b", key)]
    assert computers and files and addressed
    for key in computers:
        assert "computadora" in rows[key]["es_MX"], key
        assert "ordenador" in rows[key]["es_ES"], key
    for key in files:
        assert "archivo" in rows[key]["es_MX"], key
        assert "fichero" in rows[key]["es_ES"], key
    for key in addressed:
        assert "você" in rows[key]["pt_BR"].lower(), key


def test_formatted_and_visible_strings_are_keys():
    rows = load_rows()
    missing = sorted(_ui_keys() - set(rows))
    assert missing == [], missing[:12]


def test_fonts_are_packed_unchanged():
    for relative in FONTS:
        path = ROOT / relative
        assert path.is_file() and path.stat().st_size > 1000, relative
        importer = (ROOT / f"{relative}.import").read_text(encoding="utf-8")
        assert 'importer="keep"' in importer
    catalog_import = (ROOT / "localizations" / "messages.csv.import").read_text(encoding="utf-8")
    assert 'importer="keep"' in catalog_import
    guide = (ROOT / "localizations" / "HOW_TO_TRANSLATE.txt").read_text(encoding="utf-8")
    assert "{0}" in guide and "zh_TW" in guide and "en cell" in guide
