# **Mac 本地文档格式转换软件设计文档（大学作业场景）**

**文档版本**：v1.0  
**更新日期**：2026年11月27日  
**目标平台**：macOS（兼容 Apple Silicon 与 Intel 架构）  
核心定位：面向大学作业场景的纯本地离线文档格式互转工具，重点保障数学公式可编辑性与表格结构还原。

# **1\. 项目背景与目标**

在大学日常学习与作业提交中，学生经常需要在 Markdown（便于笔记整理、AI 辅助与公式编写）、Word（多数课程提交要求的可编辑格式）以及 PDF（用于定稿提交、查重或阅读参考资料）之间频繁切换。现有在线转换工具存在隐私泄露风险、文件大小限制或收费门槛，且传统本地工具遇到数学公式时极易出现乱码或转为不可编辑图片。

本项目旨在设计并实现一款运行在 macOS 上的纯本地离线转换软件，聚焦「大学作业（含数学公式与表格）」核心场景，实现以下目标：

* 支持 Word (.docx) 与 Markdown (.md) 高保真双向互转，保持数学公式原生可编辑。  
* 支持 Word (.docx) 与 PDF (.pdf) 双向互转，兼顾排版稳定性与公式/表格还原度。  
* 全流程本地离线处理，无云端上传，保障作业与资料隐私。  
* 支持自定义 Word 作业模板，一键统一字体、行距与表格边框样式。

# **2\. 需求规格说明**

## **2.1 功能需求**

* **Markdown → Word (.docx)**：将包含行内/行间公式和表格的 Markdown 文件转为 Word 文档，公式转为 Word 原生可编辑的 OMML 公式对象，并支持挂载自定义样式模板（reference.docx）。  
* **Word (.docx) → Markdown (.md)**：将 Word 文档转为标准 Markdown，原生公式转为美元符号包裹的数学公式语法，自动提取文档内嵌图片至同级资源目录并修正相对路径。  
* **Word (.docx) → PDF (.pdf)**：支持双引擎策略，优先调用本机已安装的 Microsoft Word 保证排版完全一致，未安装时自动降级为 LibreOffice 无头模式静默导出。  
* **PDF (.pdf) → Word (.docx)**：采用「PDF → Markdown → Word」两段式中转方案，精准识别电子版及扫描版作业中的数学公式与表格，最终生成可二次编辑的 Word 文档（同时副产品支持 PDF → Markdown 输出）。  
* **作业模板与预处理管理**：内置公式语法自动清洗（修复美元符号前后多余空格等常见格式问题），允许用户导入和切换多套课程作业 Word 模板。  
* **批量与交互体验**：支持文件拖拽导入、单文件/批量队列转换、转换进度提示及失败原因诊断日志。

## **2.2 非功能需求**

* **离线与隐私**：除首次安装引擎或下载本地识别模型外，日常转换完全断网可用。  
* **硬件适配**：在 Apple Silicon（M 系列芯片，16GB 及以上内存）上支持高精度模型；在 8GB 内存或 Intel Mac 上默认启用轻量级引擎，避免内存溢出。  
* **可维护性**：采用松耦合的引擎调度设计，各转换引擎通过标准化接口接入，便于后续替换或升级。

# **3\. 系统总体架构**

## **3.1 架构理念：以 Markdown 为中心的「3 引擎 Hub 架构」**

针对大学作业含大量数学公式的特点，本系统放弃传统的 PDF 直转 Word 方案（如 [pdf2docx](https://github.com/artifexsoftware/pdf2docx) 不仅对公式还原极差，且官方已停止积极维护），改为以 Markdown（含数学公式与表格语法）作为内部中转枢纽。整套系统仅需调度 3 类成熟的本地开源/系统组件即可覆盖全部 4 个转换方向。

## **3.2 分层架构设计**

* **表现层（UI Shell）**：负责文件拖拽、格式与模板选择、任务队列展示与日志查看。MVP 阶段可先以 Python CLI 快速验证；桌面端推荐采用原生 SwiftUI（体验最契合 macOS、体积小）  
* **业务调度层（Core Orchestrator）**：负责环境检测（EngineDetector）、文本与公式预处理（Preprocessor）、转换流水线编排（ConverterPipeline）、模板管理（TemplateManager）以及异步任务队列（TaskQueue）。  
* **转换引擎层（Local Engines）**：  
  * 核心枢纽引擎：[Pandoc](https://pandoc.org/)，负责 Markdown 与 Word 的双向转换及模板套用。  
  * 排版导出引擎：[docx2pdf](https://github.com/aljohri/docx2pdf)（调用本机 Microsoft Word）与 [LibreOffice](https://www.libreoffice.org/)（无头模式备选），负责 Word 转 PDF。  
  * PDF 解析引擎：[Pix2Text](https://github.com/breezedeus/pix2text)（轻量级默认，开源 Mathpix 替代方案）与 [MinerU](https://github.com/opendatalab/mineru) / [Marker](https://github.com/datalab-to/marker)（高精度可选，适合 Apple Silicon 16GB+ 机型），负责将含公式与表格的 PDF 解析为 Markdown。

# **4\. 核心转换链路详细设计**

| 转换方向 | 核心引擎与链路 | 公式与表格处理机制 | 主要边界与注意事项 |
| :---- | :---- | :---- | :---- |
| Markdown → Word | 预处理 → [Pandoc](https://pandoc.org/) | 将美元符号数学公式转为 Word 原生可编辑 OMML 公式；标准管道表格转为 Word 表格，通过 \--reference-doc 挂载作业模板 | 需在预处理阶段清除行内公式符号内侧多余空格，防止 Pandoc 误判为纯文本 |
| Word → Markdown | [Pandoc](https://pandoc.org/)（含媒体提取） | 原生 OMML 公式转为标准数学标记；通过 \--extract-media 提取图片并生成相对路径 | 老式 MathType 插入的公式（OLE/图片对象）无法直接转文本公式；合并单元格复杂表格可能降级为 HTML 表格 |
| Word → PDF | 优先 [docx2pdf](https://github.com/aljohri/docx2pdf)，降级 [LibreOffice](https://www.libreoffice.org/) | Word 引擎直接复用原生排版，还原度最高；LibreOffice 使用 soffice \--headless 无头导出，免装 Word | 调用 Word 会触发 macOS 自动化权限弹窗且无法完全后台静默；LibreOffice 导出复杂表格或页眉时偶有[排版偏移](https://blog.darkthread.net/blog/libreoffice-convert-docx-to-pdf-survey/) |
| PDF → Word | [Pix2Text](https://github.com/breezedeus/pix2text) / [MinerU](https://github.com/opendatalab/mineru) → 预处理 → [Pandoc](https://pandoc.org/) | 两段式中转：先通过本地 OCR/版面模型识别文字、公式与表格并输出 Markdown，再由 Pandoc 转为可编辑 Word | 转换耗时较长（取决于页数与芯片算力）；复杂双栏或手写公式仍需人工微调，同时天然附带 PDF → Markdown 功能 |

## **4.1 关键流水线步骤说明**

1. **Markdown 预处理规范（Preprocessor）**：在调用 Pandoc 生成 Word 前，对源 Markdown 执行轻量正则清洗，包括：去除行内公式起止美元符号内侧紧邻的多余空格；确保块级公式起止双美元符号前后保留空行；统一换行符为 LF 并校验图片路径有效性。  
2. **Pandoc 转换参数配置**：参照 [Pandoc 用户手册](https://pandoc.org/MANUAL.html)，Markdown 转 Word 时启用 `tex_math_dollars` 与 `pipe_tables` 扩展，并传入用户选定的 `--reference-doc` 模板路径；Word 转 Markdown 时指定 `--wrap=none` 避免不必要的硬换行，并配合 `--extract-media` 集中存放图片资源。  
3. **Word 转 PDF 双引擎策略**：启动转换时由 EngineDetector 检测 `/Applications/Microsoft Word.app` 是否存在以及用户是否开启「静默批量模式」。若存在且非静默模式，调用 [docx2pdf](https://github.com/aljohri/docx2pdf)；否则调用 [LibreOffice](https://www.libreoffice.org/) 的 `soffice --headless --convert-to pdf` 命令。  
4. **PDF 解析引擎分级策略**：软件配置项提供「轻量模式」与「高精度模式」。轻量模式调用 [Pix2Text](https://github.com/breezedeus/pix2text)，内置中英文 OCR、公式检测/识别与表格识别，内存占用可控；高精度模式支持接入 [MinerU](https://github.com/opendatalab/mineru) 或 [Marker](https://github.com/datalab-to/marker)，适合多公式学术 PDF 与扫描件，输出 Markdown 后自动接续 Markdown → Word 流水线。

# **5\. 模块设计与推荐目录结构**

## **5.1 核心模块职责**

* **EngineDetector（环境检测模块）**：启动时扫描本机 PATH 及常见安装路径（如 Homebrew 的 `/opt/homebrew/bin`），检测 Pandoc、LibreOffice、MS Word 及 Python 解析环境是否就绪，并在 UI 中给出状态指示与一键安装指引。  
* **Preprocessor（预处理模块）**：负责 Markdown 公式语法清洗、HTML 表格兼容处理及临时工作目录管理，转换完成后自动清理中间缓存文件。  
* **ConverterPipeline（转换调度模块）**：根据源文件扩展名与目标格式路由至对应转换链路，统一捕获子进程标准输出/错误流，将底层报错翻译为可读提示。  
* **TemplateManager（模板管理模块）**：维护内置默认作业模板（包含规范中英文字体、标题层级和带全框线的默认表格样式），支持用户导入自定义 .docx 模板并设为默认。  
* **TaskQueue（任务队列模块）**：支持多文件并发或串行调度（PDF 解析等重计算任务限制并发数为 1，防止内存打满），支持任务取消与失败重试。

## **5.2 推荐项目目录结构**

* `app/`：桌面端界面代码（SwiftUI 前端与桥接层）  
* `core/`：核心调度逻辑（detector.py、preprocessor.py、pipeline.py、queue.py）  
* `engines/`：各底层引擎适配器（pandoc\_adapter.py、pdf\_export\_adapter.py、pdf\_parse\_adapter.py）  
* `templates/`：内置 Word 作业样式模板（default\_homework.docx 等）  
* `tests/`：测试集与自动化回归脚本（包含含公式、表格、中英混排与扫描件的标准样本文件）

# **6\. 关键技术难点与应对策略**

* **依赖体积与分发策略**：Pandoc 单个二进制文件体积极小，可直接随应用打包；而 LibreOffice 与本地 OCR/版面识别模型动辄数百 MB 至数 GB，不建议直接打入安装包。推荐采用「核心轻量化打包 \+ 首次启动检测并引导通过 Homebrew 或应用内按需下载组件」的策略。  
* **Word 默认表格无边框问题**：Pandoc 默认生成的 Word 表格常缺少显式边框。通过在 `templates/default_homework.docx` 中预先配置好「Table」样式的边框线、单元格内边距与表头加粗，即可确保每次导出的作业表格直接达到提交标准。  
* **macOS 权限与沙盒限制**：通过 [docx2pdf](https://github.com/aljohri/docx2pdf) 调用本机 Word 时，macOS 会弹出 Apple Events 自动化授权提示。软件需在 `Info.plist` 中声明权限说明（NSAppleEventsUsageDescription），并在用户首次触发或拒绝授权时给出清晰的系统设置跳转指引，同时提供一键切换至 LibreOffice 的兜底选项。  
* **旧版 MathType 公式兼容**：若用户拖入的 Word 文档包含早期 MathType 插件生成的公式对象，系统应在转换日志中主动检测并提示「检测到非原生公式对象，已保留为图片，建议先在 Word 中转换为原生公式后再转 Markdown」。

# **7\. 开发里程碑与验收标准**

## **7.1 分阶段开发计划**

* **阶段一：核心 CLI 原型（1–2 天）**：使用 Python 打通 Pandoc（Word ↔ MD）、docx2pdf/LibreOffice（Word → PDF）及 Pix2Text（PDF → MD → Word）三条主链路，完成基础公式清洗规则与默认作业模板制作。  
* **阶段二：macOS 轻量桌面端（3–5 天）**：搭建 SwiftUI 界面，实现文件拖拽、目标格式切换、模板选择、任务进度条与环境检测面板。  
* **阶段三：高精度扩展与稳定性打磨（2–3 天）**：按需接入 [MinerU](https://github.com/opendatalab/mineru) 高精度模式选项，完善异常兜底、批量队列控制及临时文件自动回收机制。

## **7.2 大学作业场景验收用例**

| 测试样本类型 | 验证方向 | 验收通过标准 |
| :---- | :---- | :---- |
| 含行内与行间公式的实验报告（含分数、积分、矩阵、分段函数） | MD ↔ Word | Word 中公式均为原生可编辑 OMML 对象，往返转换后公式含义无丢失 |
| 含多列数据记录表的课程作业 | MD ↔ Word | 表格行列结构完整，导出 Word 时自动应用模板定义的边框与字体样式 |
| 图文与公式混排的完整课程论文 | Word → PDF | 分页合理，公式符号无乱码或截断，表格框线清晰完整 |
| 电子版含公式与表格的题目 PDF | PDF → Word | 公式成功转为可编辑 Word 公式，表格结构完整，正文段落阅读顺序正确 |
| 手机拍照或扫描版作业 PDF | PDF → Word | 通过 OCR 准确还原主要文字与数学公式，无整页卡死或内存溢出报错 |

