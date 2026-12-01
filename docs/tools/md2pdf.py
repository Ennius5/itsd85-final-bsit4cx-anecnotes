"""Turn a Markdown document into a printable PDF (A4) next to it, using headless Edge or Chrome.

Usage (from the repo root):  pip install markdown
    python docs/tools/md2pdf.py docs/05-operations/deployment-operations-manual.md
    python docs/tools/md2pdf.py docs/02-user-manual/user-manual.md

Image paths are resolved relative to the Markdown file. The intermediate HTML is deleted afterwards.
"""

import html
import re
import shutil
import subprocess
import sys
from pathlib import Path

import markdown

CSS = """
@page { size: A4; margin: 20mm 18mm; }
body { font: 10.5pt/1.5 "Segoe UI", Arial, sans-serif; color: #111; }
h1 { font-size: 20pt; margin: 0 0 6px; color: #1f3864; }
h2 { font-size: 14pt; margin: 20px 0 6px; color: #1f3864; break-after: avoid; border-bottom: 1px solid #ccd; }
h3 { font-size: 11.5pt; margin: 14px 0 4px; break-after: avoid; }
table { border-collapse: collapse; width: 100%; font-size: 9pt; margin: 6px 0 12px; }
th, td { border: 1px solid #bbb; padding: 3px 5px; text-align: left; vertical-align: top; }
th { background: #eef1f6; }
tr { break-inside: avoid; }
code { font: 8.8pt Consolas, monospace; background: #f3f3f3; padding: 0 2px; }
pre { font: 8.5pt/1.35 Consolas, monospace; background: #f6f6f6; padding: 6px 8px; white-space: pre-wrap; break-inside: avoid; }
pre code { background: none; padding: 0; }
img { max-width: 100%; }
blockquote { border-left: 3px solid #ccd; margin: 8px 0; padding: 2px 10px; color: #444; }
"""


def main(src: Path) -> None:
    text = src.read_text(encoding="utf-8")
    text = re.sub(
        r"(!\[[^\]]*\])\(([^)\s]+)\)",
        lambda m: m.group(0) if re.match(r"^[a-z]+:|^/", m.group(2)) else f"{m.group(1)}({(src.parent / m.group(2)).resolve().as_uri()})",
        text,
    )
    body = markdown.markdown(text, extensions=["tables", "fenced_code", "sane_lists", "attr_list"])
    title = re.search(r"^# (.+)$", text, flags=re.M)
    page = (
        f"<!doctype html><html><head><meta charset='utf-8'><title>{html.escape(title.group(1) if title else src.stem)}</title>"
        f"<style>{CSS}</style></head><body>{body}</body></html>"
    )
    tmp = src.with_suffix(".print.html")
    tmp.write_text(page, encoding="utf-8")
    pdf = src.with_suffix(".pdf")
    browser = next(
        (c for c in [shutil.which("msedge"), shutil.which("chrome"),
                     r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
                     r"C:\Program Files\Google\Chrome\Application\chrome.exe"] if c and Path(c).exists()),
        None,
    )
    if not browser:
        sys.exit("No Edge/Chrome found; open the .print.html file and print it to PDF.")
    subprocess.run([browser, "--headless", "--disable-gpu", "--no-pdf-header-footer",
                    f"--print-to-pdf={pdf}", tmp.as_uri()], check=True, capture_output=True)
    tmp.unlink()
    print("Wrote", pdf)


if __name__ == "__main__":
    for arg in sys.argv[1:] or [""]:
        if not arg:
            sys.exit(__doc__)
        main(Path(arg).resolve())
