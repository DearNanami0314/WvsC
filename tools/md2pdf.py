"""把 开发文档/*.md 渲染成同目录的 PDF（Edge/Chrome 无头打印）。

用法（在仓库任意位置）：
    python tools/md2pdf.py

依赖：pip install markdown pypdf
"""

import pathlib
import subprocess
import sys
import tempfile

import markdown
from pypdf import PdfReader

ROOT = pathlib.Path(__file__).resolve().parent.parent
DOCS = ROOT / "开发文档"

BROWSERS = [
    r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
    r"C:\Program Files\Microsoft\Edge\Application\msedge.exe",
    r"C:\Program Files\Google\Chrome\Application\chrome.exe",
    r"C:\Program Files (x86)\Google\Chrome\Application\chrome.exe",
]

BASE_CSS = """
* { box-sizing: border-box; }
body { font-family: "Microsoft YaHei", "Segoe UI", sans-serif; color: #1f2933; margin: 0; }
h1 { color: #16324f; page-break-after: avoid; }
h2 { color: #1a4d7a; page-break-after: avoid; }
h3, h4 { color: #24506f; page-break-after: avoid; }
ul, ol { padding: 0; }
table { width: 100%; border-collapse: collapse; }
th, td { border: 1px solid #c9d6e2; vertical-align: top; }
th { background: #edf3f9; color: #16324f; font-weight: 600; text-align: left; }
tbody tr:nth-child(even) td { background: #fafcfe; }
tr { page-break-inside: avoid; }
code { font-family: Consolas, "Courier New", monospace; background: #f1f4f7;
       color: #ab2b4f; border-radius: 3px; }
pre { background: #f6f8fa; border: 1px solid #dde4ea; border-radius: 4px;
      overflow-wrap: anywhere; page-break-inside: avoid; }
pre code { background: none; color: #243b53; padding: 0; }
blockquote { border-left: 3px solid #7aa7cc; background: #f7fafd; color: #33475b; }
strong { color: #102a43; }
a { color: #1f6fb2; text-decoration: none; }
"""

# 长文档（操作指南）
GUIDE_CSS = BASE_CSS + """
@page { size: A4; margin: 18mm 16mm 16mm 16mm; }
body { font-size: 10.5pt; line-height: 1.7; }
h1 { font-size: 21pt; margin: 0 0 14px; padding-bottom: 8px; border-bottom: 2px solid #2c5f8a; }
h2 { font-size: 15pt; margin: 22px 0 10px; padding-bottom: 5px; border-bottom: 1px solid #cfdae5; }
h3 { font-size: 12.5pt; margin: 16px 0 7px; }
h4 { font-size: 11pt; margin: 12px 0 6px; }
p { margin: 6px 0; }
ul, ol { margin: 6px 0 6px 20px; }
li { margin: 3px 0; }
table { margin: 10px 0 14px; font-size: 9pt; line-height: 1.5; }
th, td { padding: 5px 7px; }
code { font-size: 9pt; padding: 1px 4px; }
pre { padding: 9px 11px; }
pre code { font-size: 8.8pt; }
blockquote { margin: 10px 0; padding: 7px 12px; }
blockquote p { margin: 3px 0; }
hr { border: 0; border-top: 1px solid #d8e1ea; margin: 18px 0; }
img { max-width: 100%; }
"""

# 单页速查卡（紧凑）
CHEAT_CSS = BASE_CSS + """
@page { size: A4; margin: 6mm 6.5mm 5mm 6.5mm; }
body { font-size: 6.6pt; line-height: 1.28; }
h1 { font-size: 11pt; margin: 0 0 3px; padding-bottom: 2px; border-bottom: 1.4px solid #2c5f8a; }
h2 { font-size: 8.4pt; margin: 5px 0 2px; padding-bottom: 1px; border-bottom: 1px solid #cfdae5; }
h3 { font-size: 7.4pt; margin: 3px 0 1px; }
h4 { font-size: 7pt; margin: 3px 0 1px; }
p { margin: 1px 0; }
ul, ol { margin: 1px 0 1px 10px; }
li { margin: 0; }
table { margin: 2px 0 4px; font-size: 5.95pt; line-height: 1.2; }
th, td { padding: 1px 2.5px; }
code { font-size: 5.95pt; padding: 0 1px; }
pre { padding: 2px 4px; margin: 2px 0; }
pre code { font-size: 5.75pt; }
blockquote { margin: 2px 0; padding: 2px 5px; }
blockquote p { margin: 0.5px 0; }
hr { border: 0; border-top: 1px solid #d8e1ea; margin: 4px 0; }
"""

# 文件名 → 样式（未列出的用 GUIDE_CSS）
JOBS = [
    ("CSV配置工具-策划操作指南", GUIDE_CSS),
    ("CSV配置工具-速查卡", CHEAT_CSS),
    ("1.6-1.7新增技能与卡牌汇总", GUIDE_CSS),
    ("伤害类型与弱点抗力免疫", GUIDE_CSS),
    ("策划设计手册-现有内容与可实现效果", GUIDE_CSS),
]

TEMPLATE = """<!DOCTYPE html>
<html lang="zh-CN"><head><meta charset="utf-8">
<title>{title}</title><style>{css}</style></head>
<body>{body}</body></html>"""


def find_browser() -> str:
    for p in BROWSERS:
        if pathlib.Path(p).exists():
            return p
    raise SystemExit("未找到 Edge/Chrome，可执行文件路径不在预期位置。")


def convert(browser: str, name: str, css: str) -> None:
    md_path = DOCS / f"{name}.md"
    pdf_path = DOCS / f"{name}.pdf"
    if not md_path.exists():
        print(f"[SKIP] {name}: 缺少 {md_path.name}")
        return

    body = markdown.markdown(
        md_path.read_text(encoding="utf-8"),
        extensions=["tables", "fenced_code", "sane_lists", "toc"],
        output_format="html5",
    )
    html = TEMPLATE.format(title=name, css=css, body=body)

    tmp = pathlib.Path(tempfile.mkdtemp(prefix="md2pdf_"))
    html_path = tmp / "doc.html"
    html_path.write_text(html, encoding="utf-8")

    cmd = [
        browser,
        "--headless=new",
        "--disable-gpu",
        "--disable-extensions",
        "--no-pdf-header-footer",
        "--virtual-time-budget=6000",
        f"--user-data-dir={tmp / 'profile'}",
        f"--print-to-pdf={pdf_path}",
        html_path.as_uri(),
    ]
    proc = subprocess.run(
        cmd, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=240
    )

    if not pdf_path.exists():
        print(f"[FAIL] {name}: rc={proc.returncode} {proc.stderr[-300:]}")
        return

    pages = len(PdfReader(str(pdf_path)).pages)
    print(f"[OK] {name}: pages={pages} size={pdf_path.stat().st_size}")


def main() -> int:
    browser = find_browser()
    for name, css in JOBS:
        convert(browser, name, css)
    return 0


if __name__ == "__main__":
    sys.exit(main())
