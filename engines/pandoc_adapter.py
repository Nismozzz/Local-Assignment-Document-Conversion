"""Pandoc adapters for editable math, tables and extracted media."""

import logging
from pathlib import Path
from zipfile import BadZipFile, ZipFile

from core.detector import pandoc_path
from core.preprocessor import normalize_markdown
from engines.process import ConversionError, run

MARKDOWN_INPUT = "markdown+tex_math_dollars+pipe_tables-markdown_in_html_blocks"
MARKDOWN_OUTPUT = "markdown+tex_math_dollars+pipe_tables-simple_tables-multiline_tables-grid_tables"
FILTER = Path(__file__).resolve().with_name("markdown.lua")
DEFAULT_TEMPLATE = Path(__file__).resolve().parents[1] / "templates/default_homework.docx"


def require_pandoc() -> str:
    executable = pandoc_path()
    if not executable:
        raise ConversionError("找不到 Pandoc。请运行 brew install pandoc，或安装 pypandoc_binary。")
    return executable


def markdown_to_word(source: Path, output: Path, template: Path, work: Path) -> None:
    pandoc = require_pandoc()
    cleaned = work / "normalized.md"
    cleaned.write_text(normalize_markdown(source.read_text(encoding="utf-8-sig")), encoding="utf-8")
    run([
        pandoc, str(cleaned), "--from", MARKDOWN_INPUT, "--to", "docx",
        "--reference-doc", str(template), "--lua-filter", str(FILTER), "--output", str(output),
    ], cwd=source.parent)


def word_to_markdown(source: Path, output: Path, assets: str) -> None:
    pandoc = require_pandoc()
    try:
        with ZipFile(source) as document:
            markup = document.read("word/document.xml")
    except (BadZipFile, KeyError) as error:
        raise ConversionError(f"不是有效的 Word .docx 文件：{source}") from error
    if any(marker in markup for marker in (b"Equation.DSMT", b"Equation.3", b"MathType")):
        logging.warning("检测到旧式公式对象。Pandoc 可提取已有的预览图，建议在 Word 中将公式转为原生格式。")
    run([
        pandoc, str(source), "--from", "docx", "--to", MARKDOWN_OUTPUT,
        "--standalone", "--wrap=none", "--extract-media", assets, "--output", str(output),
    ], cwd=output.parent)
