"""Locate local engines in PATH and standard macOS locations."""

from importlib.util import find_spec
import os
from pathlib import Path
import shutil


def executable(name: str, *locations: Path) -> str | None:
    command = shutil.which(name)
    if command:
        return str(Path(command).absolute())
    for path in (Path("/opt/homebrew/bin") / name, Path("/usr/local/bin") / name, *locations):
        if path.is_file() and os.access(path, os.X_OK):
            return str(path)
    return None


def pandoc_path() -> str | None:
    package = find_spec("pypandoc")
    if package and package.origin:
        return executable("pandoc", Path(package.origin).parent / "files/pandoc")
    return executable("pandoc")


def soffice_path() -> str | None:
    bundle = "LibreOffice.app/Contents/MacOS/soffice"
    return executable("soffice", Path("/Applications") / bundle, Path.home() / "Applications" / bundle)


def word_path() -> Path | None:
    for directory in (Path("/Applications"), Path.home() / "Applications"):
        app = directory / "Microsoft Word.app"
        if app.is_dir():
            return app
    return None


def engine_status() -> dict[str, str | None]:
    word = word_path()
    return {
        "Pandoc": pandoc_path(),
        "Microsoft Word": str(word) if word else None,
        "docx2pdf": "已安装" if find_spec("docx2pdf") else None,
        "LibreOffice": soffice_path(),
        "Pix2Text": "已安装（模型缓存未检查）" if find_spec("pix2text") else None,
    }
