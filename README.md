# Mac 本地作业文档转换

项目提供 SwiftUI 桌面端和 Python CLI。桌面端需要 macOS 13 或更新版本。

## 桌面端

在 macOS 终端进入项目目录，使用 Xcode 或 Command Line Tools 构建应用。

```sh
bash app/build.sh
open "build/本地文档转换.app"
```

构建产物包含 Apple Silicon 和 Intel 版本。应用默认查找项目的 `.venv/bin/python`。如果 Python 装在其他位置，在「引擎状态」选择对应解释器，然后刷新引擎列表。按下方步骤安装所需引擎。

拖入文件或按 ⌘O 选择文件，为每项选择目标格式。右侧可选输出文件夹、Word 模板和 PDF 导出引擎。任务按顺序执行，底部显示批次进度，文件行提供转换日志和 Finder 定位。遇到同名文件时，桌面端会添加编号保存。

## 安装

建议使用 Python 3.12。先建立项目虚拟环境，并安装 Word 与 Markdown 互转使用的 Pandoc。

```sh
python3.12 -m venv .venv
source .venv/bin/activate
python -m pip install pypandoc_binary
python 1.py doctor
```

如果已通过 Homebrew 安装 Pandoc，CLI 会优先使用该可执行文件。各 PDF 方向的依赖可以按需安装。

- Word → PDF。使用 Microsoft Word 时，安装 `python -m pip install docx2pdf==0.1.8`。首次导出时可按 macOS 提示授予终端自动化权限。没有 Word 或 Word 导出失败时自动尝试 LibreOffice，可用 `brew install --cask libreoffice` 安装。
- PDF → Markdown 或 Word。运行 `python -m pip install -r requirements-ocr.txt`，再联网运行一次 `python 1.py prepare-ocr` 下载并初始化模型。随后识别使用 CPU 和本地模型缓存。

## 使用

```sh
python 1.py convert 作业.md --to docx
python 1.py convert 作业.docx --to md -o 复习笔记.md
python 1.py convert 作业.docx --to pdf
python 1.py convert 作业.docx --to pdf --pdf-engine libreoffice
python 1.py convert 题目.pdf --to md
python 1.py convert 题目.pdf --to docx --template 课程模板.docx
```

- 默认输出在源文件旁边。可以用 `-o` 指定完整输出路径，或用 `--force` 显式覆盖已有输出。
- Word 和 PDF 转 Markdown 时，提取出的资源保存在输出旁边的 `assets-…` 目录中。移动 Markdown 时请一并移动对应目录。
- 生成 Word 默认使用 `templates/default_homework.docx`，含 A4 页面、1.5 倍正文行距、中英文正文字体、标题样式和全边框表格。可用 `--template` 选用其他 `.docx`。
- Markdown 的图片路径以原文档目录为基准。请将外部图片先保存到本地。
- 在子命令前加 `--verbose` 可查看引擎诊断信息，例如 `python 1.py --verbose convert 作业.md --to docx`。
- OCR 输出仍需核对。Pix2Text 检测到表格但无法生成行列时，会保留该区域的图片并报告页码。
