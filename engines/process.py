"""Report subprocess failures and diagnostics consistently."""

import logging
from pathlib import Path
import subprocess


class ConversionError(Exception):
    pass


def run(args: list[str], *, cwd: Path) -> None:
    result = subprocess.run(
        args, cwd=cwd, capture_output=True, text=True, errors="replace"
    )
    if result.returncode:
        details = result.stderr.strip() or result.stdout.strip()
        raise ConversionError(
            f"{Path(args[0]).name} 执行失败（退出码 {result.returncode}）\n{details}"
        )
    if result.stderr.strip():
        logging.warning("%s", result.stderr.strip())
    if result.stdout.strip():
        logging.debug("%s", result.stdout.strip())
