"""Command-line entry point for local coursework document conversion."""

import argparse
import json
import logging
from pathlib import Path
import sys
from tempfile import TemporaryDirectory

from core.detector import engine_status
from core.pipeline import convert
from engines.pandoc_adapter import DEFAULT_TEMPLATE
from engines.pdf_parse_adapter import run_pix2text
from engines.process import ConversionError


def main() -> int:
    parser = argparse.ArgumentParser(description="本地作业文档格式转换")
    parser.add_argument("--verbose", action="store_true", help="显示引擎调试信息")
    commands = parser.add_subparsers(dest="command", required=True)
    doctor = commands.add_parser("doctor", help="检查本地引擎")
    doctor.add_argument("--json", action="store_true", help="输出 JSON")
    commands.add_parser("prepare-ocr", help="联网下载并初始化 Pix2Text 模型")

    command = commands.add_parser("convert", help="转换单个文档")
    command.add_argument("source", type=Path, help="输入 .md、.docx 或 .pdf 文件")
    command.add_argument("--to", choices=("md", "docx", "pdf"), required=True, help="目标格式")
    command.add_argument("-o", "--output", type=Path, help="默认输出到源文件同目录")
    command.add_argument("--template", type=Path, help="生成 .docx 时使用的模板")
    command.add_argument("--pdf-engine", choices=("auto", "word", "libreoffice"),
                         help="Word 导出 PDF 的引擎，默认自动选择")
    command.add_argument("--force", action="store_true", help="覆盖已有的目标文件")
    args = parser.parse_args()
    logging.basicConfig(level=logging.DEBUG if args.verbose else logging.INFO, format="%(message)s")

    try:
        if args.command == "doctor":
            status = engine_status()
            status["默认模板"] = str(DEFAULT_TEMPLATE) if DEFAULT_TEMPLATE.is_file() else None
            if args.json:
                print(json.dumps(status, ensure_ascii=False))
            else:
                for name, value in status.items():
                    print(f"{name}: {value or '未找到'}")
        elif args.command == "prepare-ocr":
            logging.info("初始化 Pix2Text，首次运行将下载本地模型。")
            with TemporaryDirectory(prefix="prepare-ocr-") as work:
                run_pix2text(Path(work))
            print("Pix2Text 模型已就绪。")
        else:
            if args.template and args.to != "docx":
                command.error("--template 仅用于输出 .docx。")
            if args.pdf_engine and (args.to != "pdf" or args.source.suffix.lower() != ".docx"):
                command.error("--pdf-engine 仅用于 Word 导出 PDF。")
            output = convert(
                args.source, args.to, args.output, template=args.template or DEFAULT_TEMPLATE,
                pdf_engine=args.pdf_engine or "auto", overwrite=args.force,
            )
            print(output)
    except KeyboardInterrupt:
        logging.error("操作已取消。")
        return 130
    except (ConversionError, OSError, UnicodeError) as error:
        logging.error("%s", error)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
