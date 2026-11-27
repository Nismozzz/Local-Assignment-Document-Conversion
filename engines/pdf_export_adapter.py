"""Prefer Microsoft Word and fall back to LibreOffice for PDF export."""

from importlib.util import find_spec
import logging
from pathlib import Path
import shutil

from core.detector import soffice_path, word_path
from engines.process import ConversionError, run


def word_to_pdf(source: Path, output: Path, work: Path, engine: str) -> None:
    failure = None
    package = find_spec("docx2pdf") if engine != "libreoffice" else None
    if package and package.origin and word_path():
        logging.info("使用 Microsoft Word 导出 PDF")
        try:
            word_source = source
            if source.suffix != ".docx":
                word_source = work / "input.docx"
                shutil.copyfile(source, word_source)
            script = Path(package.origin).with_name("convert.jxa")
            run([
                "/usr/bin/osascript", "-l", "JavaScript", str(script),
                str(word_source), str(output), "true",
            ], cwd=work)
            if not output.is_file() or output.stat().st_size == 0:
                raise ConversionError("Microsoft Word 未生成 PDF。")
            return
        except ConversionError as error:
            failure = f"{error}\n请检查 macOS「隐私与安全性 → 自动化」中的 Microsoft Word 权限。"
            if engine == "word":
                raise ConversionError(failure) from error
            logging.warning("%s\n尝试使用 LibreOffice。", failure)
    elif engine == "word":
        raise ConversionError("Word 导出需要 Microsoft Word 和 docx2pdf（python -m pip install docx2pdf）。")

    soffice = soffice_path()
    if not soffice:
        message = "找不到可用的 PDF 导出引擎。请安装 LibreOffice（brew install --cask libreoffice）"
        if engine == "auto":
            message += "，或使用 Microsoft Word 和 docx2pdf"
        raise ConversionError(f"{message}。\n{failure}" if failure else f"{message}。")

    logging.info("使用 LibreOffice 导出 PDF")
    export_dir = work / "libreoffice"
    export_dir.mkdir()
    run([
        soffice, f"-env:UserInstallation={(work / 'lo-profile').as_uri()}",
        "--headless", "--convert-to", "pdf:writer_pdf_Export", "--outdir",
        str(export_dir), str(source),
    ], cwd=work)
    exported = export_dir / source.with_suffix(".pdf").name
    if not exported.is_file() or exported.stat().st_size == 0:
        raise ConversionError("LibreOffice 未生成 PDF，请检查 Word 源文件能否打开。")
    shutil.move(exported, output)
