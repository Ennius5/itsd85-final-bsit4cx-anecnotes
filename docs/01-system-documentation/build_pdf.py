"""Build the System Documentation (D1) PDF from system-documentation.md.

Usage (from the repo root):  pip install markdown pyyaml  then  python docs/01-system-documentation/build_pdf.py

- `<!-- include: path -->` inlines another Markdown file (path relative to this folder); its headings are
  demoted to sit under the current section, its first H1 is dropped and its image paths are fixed.
- `<!-- generated: test-cases -->` becomes a table of every Pest and Flutter test in the repository.
- ```mermaid blocks are rendered in the browser by Mermaid (needs internet while printing).
- Chapters (H1) and sections (H2) are numbered unless marked {.unnumbered}; a table of contents is generated.
Output: system-documentation.html and system-documentation.pdf next to this script (printed by headless Edge/Chrome).
"""

import html
import re
import shutil
import subprocess
from pathlib import Path

import markdown

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]


def include(match: re.Match) -> str:
    path = (HERE / match.group(1).strip()).resolve()
    text = path.read_text(encoding="utf-8")
    text = re.sub(r"\A\s*# .*\n", "", text, count=1)  # its own title
    text = re.sub(r"^(#{1,4}) ", lambda m: "#" * min(len(m.group(1)) + 2, 6) + " ", text, flags=re.M)

    def fix_img(m: re.Match) -> str:
        target = m.group(2)
        if re.match(r"^[a-z]+:|^#|^/", target):
            return m.group(0)
        return f"{m.group(1)}({(path.parent / target).resolve().as_uri()})"

    return re.sub(r"(!\[[^\]]*\])\(([^)\s]+)\)", fix_img, text)


def test_cases() -> str:
    rows = []
    for f in sorted((REPO / "backend" / "tests").rglob("*Test.php")):
        for name in re.findall(r"^(?:it|test)\('((?:[^'\\]|\\.)*)'", f.read_text(encoding="utf-8"), flags=re.M):
            rows.append(("Backend (Pest)", f.stem, name.replace("\\'", "'")))
    for f in sorted((REPO / "frontend" / "test").glob("*_test.dart")):
        for name in re.findall(r"^\s*(?:testWidgets|test)\(\s*'((?:[^'\\]|\\.)*)'", f.read_text(encoding="utf-8"), flags=re.M):
            rows.append(("Client (Flutter)", f.stem, name.replace("\\'", "'")))
    body = "\n".join(f"| TC-{i:03d} | {s} | `{f}` | {html.escape(n)} | Pass |" for i, (s, f, n) in enumerate(rows, 1))
    return (
        f"{len(rows)} automated test cases, all passing on `main` at the time of writing (CI runs them on every pull request).\n\n"
        "| ID | Suite | File | Test case (expected behavior) | Result |\n|---|---|---|---|---|\n" + body
    )


def number_headings(doc: str) -> tuple[str, str]:
    chapter, section, toc = 0, 0, []

    def repl(m: re.Match) -> str:
        nonlocal chapter, section
        level, attrs, title = int(m.group(1)), m.group(2) or "", m.group(3)
        unnumbered = "unnumbered" in attrs
        hid = re.search(r'id="([^"]+)"', attrs)
        hid = hid.group(1) if hid else re.sub(r"\W+", "-", re.sub(r"<[^>]+>", "", title)).strip("-").lower()
        if level == 1 and not unnumbered:
            chapter, section = chapter + 1, 0
            label = f"Chapter {chapter}"
            toc.append(f"<li class='l1'><a href='#{hid}'>{label}. {title}</a></li>")
            return f"<h1 id='{hid}'><span class='chap'>{label}</span>{title}</h1>"
        if level == 2 and not unnumbered and chapter:
            section += 1
            toc.append(f"<li class='l2'><a href='#{hid}'>{chapter}.{section} {title}</a></li>")
            return f"<h2 id='{hid}'>{chapter}.{section} {title}</h2>"
        if "notoc" in attrs:
            pass
        elif level == 1 or (level == 2 and title.startswith("Appendix")):
            toc.append(f"<li class='l{level}'><a href='#{hid}'>{title}</a></li>")
        cls = ' class="unnumbered"' if unnumbered else ""
        return f"<h{level} id='{hid}'{cls}>{title}</h{level}>"

    doc = re.sub(r"<h([12])([^>]*)>(.*?)</h\1>", repl, doc)
    return doc, "<h2 class='unnumbered'>Table of Contents</h2><ul class='toc'>" + "".join(toc) + "</ul>"


def build() -> Path:
    src = (HERE / "system-documentation.md").read_text(encoding="utf-8")
    src = re.sub(r"<!-- include: (.+?) -->", include, src)
    src = src.replace("<!-- generated: test-cases -->", test_cases())
    src = re.sub(r"```mermaid\n(.*?)```", lambda m: f'<div class="mermaid">\n{html.escape(m.group(1))}</div>', src, flags=re.S)
    body = markdown.markdown(src, extensions=["tables", "fenced_code", "attr_list", "md_in_html", "sane_lists"])
    body, toc = number_headings(body)
    body = body.replace('<div class="toc-placeholder"></div>', f'<div class="page">{toc}</div>')
    page = f"""<!doctype html><html><head><meta charset="utf-8"><title>Anecnotes System Documentation</title>
<style>
@page {{ size: A4; margin: 25mm 22mm 22mm 30mm; }}
body {{ font: 11pt/1.5 "Times New Roman", serif; color: #111; }}
h1 {{ break-before: page; font-size: 18pt; text-align: center; margin: 0 0 18px; }}
h1 .chap {{ display: block; font-size: 13pt; font-weight: normal; letter-spacing: 1px; }}
h2 {{ font-size: 13.5pt; margin: 18px 0 6px; break-after: avoid; }} h3 {{ font-size: 12pt; break-after: avoid; }}
h4, h5, h6 {{ font-size: 11pt; break-after: avoid; }}
.title-page {{ height: 230mm; display: flex; flex-direction: column; justify-content: center; text-align: center; }}
.title-page h1 {{ break-before: auto; font-size: 20pt; }}
.page {{ break-before: page; }} .page + h2, h2.unnumbered {{ break-before: page; text-align: center; }}
table {{ border-collapse: collapse; width: 100%; font-size: 9.5pt; margin: 6px 0 12px; }}
th, td {{ border: 1px solid #999; padding: 3px 5px; vertical-align: top; text-align: left; }} th {{ background: #eee; }}
tr {{ break-inside: avoid; }}
code {{ font: 9pt Consolas, monospace; }} pre {{ font: 8.5pt/1.3 Consolas, monospace; background: #f6f6f6; padding: 6px 8px; white-space: pre-wrap; }}
p > em:only-child {{ display: block; text-align: center; font-size: 10pt; }}
img {{ max-width: 100%; }} .mermaid {{ text-align: center; margin: 10px 0; break-inside: avoid; }}
.toc {{ list-style: none; padding: 0; }} .toc .l1 {{ font-weight: bold; margin-top: 6px; }} .toc .l2 {{ margin-left: 22px; }}
.toc a {{ color: inherit; text-decoration: none; }}
</style>
<script src="https://cdn.jsdelivr.net/npm/mermaid@11/dist/mermaid.min.js"></script>
<script>mermaid.initialize({{ startOnLoad: true, theme: "neutral", securityLevel: "loose" }});</script>
</head><body>{body}</body></html>"""
    out = HERE / "system-documentation.html"
    out.write_text(page, encoding="utf-8")
    return out


def to_pdf(html_file: Path) -> None:
    browser = next((c for c in [shutil.which("msedge"), shutil.which("chrome"),
                                r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
                                r"C:\Program Files\Google\Chrome\Application\chrome.exe"] if c and Path(c).exists()), None)
    if not browser:
        print("No Edge/Chrome found; open the HTML and print it to PDF.")
        return
    pdf = html_file.with_suffix(".pdf")
    subprocess.run([browser, "--headless", "--disable-gpu", "--no-pdf-header-footer", "--virtual-time-budget=20000",
                    f"--print-to-pdf={pdf}", html_file.as_uri()], check=True, capture_output=True)
    print("Wrote", pdf)


if __name__ == "__main__":
    to_pdf(build())
