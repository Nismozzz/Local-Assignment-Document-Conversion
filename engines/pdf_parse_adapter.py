"""Run the CPU Pix2Text engine in its own process."""

from importlib.util import find_spec
import logging
import os
from pathlib import Path
import socket
import sys


def run_pix2text(work: Path, *args: str) -> None:
    from engines.process import ConversionError, run

    if not find_spec("pix2text"):
        raise ConversionError("请先安装 PDF 识别依赖（python -m pip install -r requirements-ocr.txt）。")
    try:
        run([sys.executable, str(Path(__file__).resolve()), *args], cwd=work)
    except ConversionError as error:
        hint = "" if not args else "\n若模型尚未完整下载，请联网运行 python 1.py prepare-ocr。"
        raise ConversionError(f"Pix2Text 执行失败。\n{error}{hint}") from error


def pdf_to_markdown(source: Path, output: Path, assets: str) -> None:
    logging.info("使用 Pix2Text 识别 PDF（CPU）")
    run_pix2text(output.parent, str(source), str(output), assets)


def block_network(event: str, args: tuple) -> None:
    dns_lookup = event in {"socket.getaddrinfo", "socket.gethostbyname", "socket.gethostbyaddr"}
    remote_connection = event == "socket.connect" and args[0].family in {socket.AF_INET, socket.AF_INET6}
    if dns_lookup or remote_connection:
        raise OSError("PDF 识别使用本地模型，请先运行 prepare-ocr 下载所需文件。")


def worker(args: list[str]) -> None:
    os.environ["HF_HUB_DISABLE_TELEMETRY"] = "1"
    os.environ["WANDB_MODE"] = "disabled"
    os.environ.setdefault("YOLO_CONFIG_DIR", str(Path.cwd() / ".yolo"))
    if args:
        os.environ["HF_HUB_OFFLINE"] = "1"
        os.environ["YOLO_OFFLINE"] = "true"
        sys.addaudithook(block_network)

    from pix2text import Pix2Text
    from pix2text.layout_parser import ElementType

    engine = Pix2Text.from_config(device="cpu")
    if args:
        source, output, assets = args
        document = engine.recognize_pdf(source)
        for page in document.pages:
            for element in page.elements:
                if element.type == ElementType.TABLE and (
                    not element.text.strip() or "Invalid XML input:" in element.text
                ):
                    # Keep the original table region when Pix2Text cannot recover its rows.
                    element.type = ElementType.FIGURE
                    logging.warning("第 %s 页有表格未能识别，已保留该区域的图片。", page.number + 1)
        asset_dir = Path(assets)
        markdown = document.to_markdown(asset_dir, root_url=assets, markdown_fn=None)
        if not markdown.strip():
            raise ValueError("PDF 未识别到可输出的内容。")
        Path(output).write_text(markdown + "\n", encoding="utf-8")


if __name__ == "__main__":
    worker(sys.argv[1:])
