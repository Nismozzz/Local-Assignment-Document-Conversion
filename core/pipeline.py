"""Route conversions and only publish completed output."""

import logging
import os
from pathlib import Path
import shutil
from tempfile import TemporaryDirectory
from uuid import uuid4

from engines.pandoc_adapter import DEFAULT_TEMPLATE, markdown_to_word, require_pandoc, word_to_markdown
from engines.pdf_export_adapter import word_to_pdf
from engines.pdf_parse_adapter import pdf_to_markdown
from engines.process import ConversionError

TARGETS = {
    ".md": ("docx",),
    ".markdown": ("docx",),
    ".docx": ("md", "pdf"),
    ".pdf": ("md", "docx"),
}


def convert(
    source: Path,
    target: str,
    output: Path | None = None,
    *,
    template: Path = DEFAULT_TEMPLATE,
    pdf_engine: str = "auto",
    overwrite: bool = False,
) -> Path:
    source = source.expanduser().resolve(strict=True)
    if not source.is_file():
        raise ConversionError(f"输入路径必须指向文件：{source}")
    extension = source.suffix.lower()
    if target not in TARGETS.get(extension, ()):
        raise ConversionError(f"不支持 {extension or '无扩展名'} → .{target} 转换。")

    output = (output or source.with_suffix(f".{target}")).expanduser().absolute()
    if output.suffix.lower() != f".{target}":
        raise ConversionError(f"输出文件扩展名必须是 .{target}。")
    if output.resolve() == source or (output.exists() and output.samefile(source)):
        raise ConversionError("输入与输出指向同一个文件。")
    if not overwrite and (output.exists() or output.is_symlink()):
        raise ConversionError(f"输出已存在：{output}。如需覆盖，请使用 --force。")
    if output.is_dir():
        raise ConversionError(f"输出路径是目录：{output}")

    if target == "docx":
        require_pandoc()
        template = template.expanduser().resolve()
        if template.suffix.lower() != ".docx" or not template.is_file():
            raise ConversionError(f"找不到有效的 .docx 模板路径：{template}")

    output.parent.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(prefix=".conversion-", dir=output.parent) as staging:
        work = Path(staging)
        staged_output = work / f"result.{target}"
        assets = f"assets-{uuid4().hex[:12]}"
        logging.info("转换 %s → %s", source.name, output.name)
        if extension == ".pdf":
            markdown = staged_output if target == "md" else work / "ocr.md"
            pdf_to_markdown(source, markdown, assets)
            if target == "docx":
                markdown_to_word(markdown, staged_output, template, work)
        elif target == "docx":
            markdown_to_word(source, staged_output, template, work)
        elif target == "md":
            word_to_markdown(source, staged_output, assets)
        else:
            word_to_pdf(source, staged_output, work, pdf_engine)

        if not staged_output.is_file():
            raise ConversionError("引擎未生成输出文件。")
        staged_assets = work / assets
        published_assets = None
        try:
            if target == "md" and staged_assets.is_dir() and any(staged_assets.iterdir()):
                published_assets = staged_assets.rename(output.parent / assets)
            if overwrite:
                os.replace(staged_output, output)
            else:
                os.link(staged_output, output)
        except (OSError, KeyboardInterrupt):
            if published_assets and staged_output.exists():
                # Markdown may already have been linked just before an interrupt.
                if not output.exists() or not staged_output.samefile(output):
                    shutil.rmtree(published_assets)
            raise
    return output
