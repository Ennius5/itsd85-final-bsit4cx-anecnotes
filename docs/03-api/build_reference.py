"""Build the API Reference (D3) from openapi.yaml: a printable HTML page, then a PDF via headless Edge or Chrome.

Usage (from the repo root):
    python docs/03-api/build_reference.py [--check backend-export.json]

--check compares the operations in this spec with a Scramble export of the code
(`php artisan scramble:export --path=...`) and stops if they differ, so the PDF never lists an
endpoint that does not exist. PUT and PATCH count as the same operation (Laravel routes both).
"""

import html
import json
import re
import shutil
import subprocess
import sys
from datetime import date
from pathlib import Path

import yaml

HERE = Path(__file__).resolve().parent
SPEC = yaml.safe_load((HERE / "openapi.yaml").read_text(encoding="utf-8"))
METHODS = ["get", "post", "put", "patch", "delete"]


def ops_of(paths: dict, prefix: str = "") -> set:
    norm = lambda m: "PUT/PATCH" if m in ("put", "patch") else m.upper()  # noqa: E731
    return {(norm(m), prefix + p) for p, item in paths.items() for m in item if m in METHODS}


def check(export_file: str) -> None:
    code = json.loads(Path(export_file).read_text(encoding="utf-8"))
    base = code.get("servers", [{}])[0].get("url", "")
    prefix = "/api" if base.rstrip("/").endswith("/api") else ""
    in_code = {o for o in ops_of(code["paths"], prefix) if not o[1].startswith("/api/docs")}
    in_spec = ops_of(SPEC["paths"])
    if in_code != in_spec:
        print("Spec and code differ.\n  only in spec:", sorted(in_spec - in_code), "\n  only in code:", sorted(in_code - in_spec))
        sys.exit(1)
    print(f"OK: {len(in_spec)} operations match the code.")


def ref(obj):
    """Resolve a local $ref (one level is enough for this spec)."""
    if isinstance(obj, dict) and "$ref" in obj:
        node = SPEC
        for part in obj["$ref"].lstrip("#/").split("/"):
            node = node[part]
        return node
    return obj


def md(text: str | None) -> str:
    """Tiny Markdown: paragraphs, '- ' lists, `code`, **bold**."""
    if not text:
        return ""
    out = []
    for block in re.split(r"\n\s*\n", text.strip()):
        lines = block.strip().splitlines()
        inline = lambda s: re.sub(r"\*\*(.+?)\*\*", r"<b>\1</b>", re.sub(r"`([^`]+)`", r"<code>\1</code>", html.escape(s)))  # noqa: E731
        if all(line.lstrip().startswith("- ") for line in lines):
            out.append("<ul>" + "".join(f"<li>{inline(line.lstrip()[2:])}</li>" for line in lines) + "</ul>")
        else:
            out.append(f"<p>{inline(' '.join(line.strip() for line in lines))}</p>")
    return "".join(out)


def example_json(value) -> str:
    """Pretty-print, but keep any object or list that fits in 90 characters on one line."""

    def dump(v, indent=0):
        flat = json.dumps(v, ensure_ascii=False, default=str)
        if len(flat) + indent <= 125 or not isinstance(v, (dict, list)):
            return flat
        pad = " " * (indent + 2)
        if isinstance(v, dict):
            inner = ",\n".join(f"{pad}{json.dumps(k)}: {dump(x, indent + 2)}" for k, x in v.items())
            return "{\n" + inner + "\n" + " " * indent + "}"
        return "[\n" + ",\n".join(pad + dump(x, indent + 2) for x in v) + "\n" + " " * indent + "]"

    return f"<pre>{html.escape(dump(value))}</pre>"


def schema_type(s: dict) -> str:
    if "$ref" in s:
        name = s["$ref"].split("/")[-1]
        return f'<a href="#schema-{name}">{name}</a>'
    t = s.get("type", "object")
    if isinstance(t, list):
        t = " | ".join(t)
    if t == "array":
        return f"array of {schema_type(s.get('items', {}))}"
    if "enum" in s:
        return f"{t}: " + ", ".join(f"<code>{html.escape(str(v))}</code>" for v in s["enum"])
    return t + (f" ({s['format']})" if "format" in s else "")


def props_table(s: dict) -> str:
    s = ref(s)
    props = s.get("properties")
    if not props:
        return ""
    req = set(s.get("required", []))
    rows = "".join(
        f"<tr><td><code>{k}</code>{' *' if k in req else ''}</td><td>{schema_type(v)}</td><td>{md(v.get('description'))}</td></tr>"
        for k, v in props.items()
    )
    return f"<table><tr><th>Field</th><th>Type</th><th>Notes</th></tr>{rows}</table>"


def body_html(content: dict, schema_if_no_example: bool = False) -> str:
    out = []
    for mime, c in (content or {}).items():
        out.append(f"<div class='mime'>{html.escape(mime)}</div>")
        if "schema" in c and not (schema_if_no_example and "example" in c):
            sch = c["schema"]
            out.append(props_table(sch) or f"<p>Schema: {schema_type(sch)}</p>")
        if "example" in c:
            out.append(example_json(c["example"]))
    return "".join(out)


def operation(path: str, method: str, op: dict, shared_params: list) -> str:
    h = [f"<section class='op'><h3><span class='m {method}'>{method.upper()}</span> <code>{html.escape(path)}</code></h3>"]
    h.append(f"<p class='summary'>{html.escape(op.get('summary', ''))}</p>{md(op.get('description'))}")
    if op.get("x-roles") and "Roles:" not in (op.get("description") or ""):
        h.append(f"<p><b>Roles:</b> {', '.join(op['x-roles'])}</p>")
    if op.get("security") == []:
        h.append("<p><b>Authentication:</b> none (public or signed URL).</p>")
    params = [ref(p) for p in shared_params + op.get("parameters", [])]
    if params:
        rows = "".join(
            f"<tr><td><code>{p['name']}</code>{' *' if p.get('required') else ''}</td><td>{p['in']}</td>"
            f"<td>{schema_type(p.get('schema', {}))}</td><td>{md(p.get('description'))}"
            f"{' e.g. <code>' + html.escape(str(p['example'])) + '</code>' if 'example' in p else ''}</td></tr>"
            for p in params
        )
        h.append(f"<h4>Parameters</h4><table><tr><th>Name</th><th>In</th><th>Type</th><th>Notes</th></tr>{rows}</table>")
    if "requestBody" in op:
        h.append("<h4>Request body</h4>" + body_html(ref(op["requestBody"]).get("content")))
    h.append("<h4>Responses</h4>")
    shared_errors = []
    for code, r in op.get("responses", {}).items():
        if "$ref" in r and "/components/responses/" in r["$ref"]:
            shared_errors.append(str(code))  # described once, under "Common error responses"
            continue
        r = ref(r)
        h.append(f"<div class='resp'><b>{code}</b> {html.escape(r.get('description', ''))}</div>")
        h.append(body_html(r.get("content"), schema_if_no_example=True))
    if shared_errors:
        h.append(f"<div class='resp'><b>Errors:</b> {', '.join(shared_errors)} (see <a href='#errors'>Common error responses</a>)</div>")
    return "".join(h) + "</section>"


def build_html() -> str:
    info = SPEC["info"]
    by_tag: dict[str, list] = {t["name"]: [] for t in SPEC.get("tags", [])}
    for path, item in SPEC["paths"].items():
        shared = item.get("parameters", [])
        for m in METHODS:
            if m in item:
                tag = (item[m].get("tags") or ["Other"])[0]
                by_tag.setdefault(tag, []).append(operation(path, m, item[m], shared))
    toc = "".join(f"<li><a href='#tag-{t}'>{t}</a> ({len(o)})</li>" for t, o in by_tag.items() if o)
    body = "".join(f"<h2 id='tag-{t}'>{t}</h2>{''.join(o)}" for t, o in by_tag.items() if o)
    errors = "".join(
        f"<div class='resp'><b>{html.escape(k)}</b> {html.escape(ref(v).get('description', ''))}</div>"
        for k, v in SPEC["components"].get("responses", {}).items()
    )
    schemas = "".join(
        f"<section class='op' id='schema-{name}'><h3>{name}</h3>{md(s.get('description'))}{props_table(s) or '<p>' + schema_type(s) + '</p>'}</section>"
        for name, s in SPEC["components"].get("schemas", {}).items()
    )
    return f"""<!doctype html><html><head><meta charset="utf-8"><title>{info['title']} Reference</title>
<style>
@page {{ size: A4; margin: 12mm 12mm; }}
body {{ font: 9pt/1.3 "Segoe UI", Arial, sans-serif; color: #1a1a1a; }}
h1 {{ font-size: 24pt; margin: 0 0 4px; }} h2 {{ font-size: 16pt; border-bottom: 2px solid #333; margin-top: 22px; break-after: avoid; }}
h3 {{ font-size: 12pt; margin: 0 0 4px; }} h4 {{ font-size: 10pt; margin: 10px 0 4px; text-transform: uppercase; color: #555; }}
.cover {{ height: 240mm; display: flex; flex-direction: column; justify-content: center; }}
.op {{ border: 1px solid #ccc; border-radius: 6px; padding: 8px 10px; margin: 6px 0; }}
.m {{ display: inline-block; min-width: 52px; text-align: center; color: #fff; border-radius: 4px; font-size: 9pt; padding: 1px 6px; }}
.get {{ background: #2b6cb0; }} .post {{ background: #2f855a; }} .put, .patch {{ background: #b7791f; }} .delete {{ background: #c53030; }}
.summary {{ font-weight: 600; margin: 2px 0; }}
table {{ border-collapse: collapse; width: 100%; font-size: 8.5pt; margin: 4px 0; }}
th, td {{ border: 1px solid #ddd; padding: 3px 6px; text-align: left; vertical-align: top; }} th {{ background: #f3f3f3; }}
td p {{ margin: 0; }} code {{ font: 9pt Consolas, monospace; background: #f4f4f4; padding: 0 3px; }}
pre {{ font: 7.5pt/1.3 Consolas, monospace; background: #f7f7f7; border: 1px solid #e3e3e3; padding: 6px 8px; white-space: pre-wrap; word-break: break-word; }}
.cols {{ column-count: 2; column-gap: 10px; }} .cols .op {{ break-inside: avoid; margin-top: 0; }}
.mime {{ font-size: 8.5pt; color: #666; }} .resp {{ margin: 3px 0; }}
</style></head><body>
<div class="cover"><h1>{info['title']} Reference</h1><p style="font-size:13pt">{html.escape(info.get('summary', ''))}</p>
<p>Version {info['version']} · {date.today().isoformat()}<br>{html.escape(info.get('contact', {}).get('name', ''))}<br>ITSD 85 Final Project · Documentation set D3</p>
<p>Generated from <code>docs/03-api/openapi.yaml</code> by <code>docs/03-api/build_reference.py</code>. The live, code-generated version is served by the app at <code>/api/docs</code>.</p></div>
<h2 id="intro">1. Overview</h2>{md(info.get('description'))}
<p><b>Base URL:</b> <code>http(s)://&lt;host&gt;/api</code>. All versioned endpoints are under <code>/api/v1</code>. Requests and responses are JSON (<code>Accept: application/json</code>); single resources are wrapped in <code>data</code>, lists are paginated with <code>data</code> + <code>meta</code>. Times are ISO 8601 with offset.</p>
<p><b>Rate limit:</b> authenticated endpoints are throttled per user; exceeding it returns <code>429</code>.</p>
<h4>Contents</h4><ol>{toc}<li><a href="#errors">Common error responses</a></li><li><a href="#schemas">Schemas</a></li></ol>
{body}
<h2 id="errors">Common error responses</h2>{errors}
{example_json({"message": "The given data was invalid.", "errors": {"email": ["The email field is required."]}})}
<h2 id="schemas">Schemas</h2><div class="cols">{schemas}</div>
</body></html>"""


def to_pdf(html_file: Path, pdf_file: Path) -> None:
    candidates = [
        shutil.which("msedge"), shutil.which("chrome"), shutil.which("google-chrome"),
        r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
        r"C:\Program Files\Google\Chrome\Application\chrome.exe",
    ]
    browser = next((c for c in candidates if c and Path(c).exists()), None)
    if not browser:
        print("No Edge/Chrome found; open the HTML and print to PDF by hand.")
        return
    subprocess.run([browser, "--headless", "--disable-gpu", "--no-pdf-header-footer",
                    f"--print-to-pdf={pdf_file}", html_file.as_uri()], check=True, capture_output=True)
    print("Wrote", pdf_file)


if __name__ == "__main__":
    if "--check" in sys.argv:
        check(sys.argv[sys.argv.index("--check") + 1])
    out = HERE / "api-reference.html"
    out.write_text(build_html(), encoding="utf-8")
    print("Wrote", out)
    to_pdf(out, HERE / "api-reference.pdf")
