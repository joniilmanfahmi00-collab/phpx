#!/usr/bin/env python3
"""Render markdown docs to PDF (RC rendition, reproducible, no external engine).

Usage:
    python scripts/render-pdf.py docs/operations/a.md [docs/operations/b.md ...]

Output: same path with .pdf extension. Requires: pip install markdown fpdf2.
Non-latin1 glyphs (emoji, arrows) are folded to ASCII so core fonts suffice.
"""
import re
import sys
from pathlib import Path

import markdown
from fpdf import FPDF

FOLD = {
    "✅": "[OK]", "❌": "[X]", "⚠️": "[!]", "🎯": "[*]", "🚀": "[>>]",
    "🙏": "", "💡": "[i]", "⏳": "[...]", "🎉": "[*]",
    "→": "->", "—": "--", "–": "-", "‘": "'", "’": "'",
    "“": '"', "”": '"', "…": "...", "•": "- ", "✔": "[v]",
    "✓": "[v]", "✗": "[x]", "★": "*", "·": "-",
}


def fold(text: str) -> str:
    for src, dst in FOLD.items():
        text = text.replace(src, dst)
    return "".join(c if ord(c) < 256 else "?" for c in text)


class DocPDF(FPDF):
    def __init__(self, title: str):
        super().__init__()
        self.doc_title = title
        self.set_auto_page_break(True, margin=20)

    def header(self):
        if self.page_no() == 1:
            return
        self.set_font("Helvetica", "I", 8)
        self.set_text_color(110, 110, 110)
        self.cell(0, 8, fold(self.doc_title), align="C", new_x="LMARGIN", new_y="NEXT")
        self.ln(2)

    def footer(self):
        self.set_y(-15)
        self.set_font("Helvetica", "", 8)
        self.set_text_color(110, 110, 110)
        self.cell(0, 10, f"PHPX RC docs - page {self.page_no()}/{{nb}}", align="C")


def md_to_html(path: Path) -> tuple[str, str]:
    text = path.read_text(encoding="utf-8")
    title = "PHPX doc"
    m = re.search(r"^#\s+(.+)$", text, re.MULTILINE)
    if m:
        title = m.group(1).strip()
    html = markdown.markdown(fold(text), extensions=["tables", "fenced_code"])
    return title, html


def render(src: str) -> str:
    path = Path(src)
    title, html = md_to_html(path)
    pdf = DocPDF(title)
    pdf.alias_nb_pages("{nb}")
    pdf.set_margins(18, 15, 18)
    pdf.add_page()
    pdf.set_font("Helvetica", "B", 16)
    pdf.multi_cell(0, 9, fold(title))
    pdf.set_font("Helvetica", "", 9)
    pdf.set_text_color(110, 110, 110)
    pdf.cell(0, 7, f"Source: {path.as_posix()}")
    pdf.ln(10)
    pdf.set_text_color(0, 0, 0)
    pdf.set_font("Helvetica", "", 10)
    # Drop the first h1 from body (already used as cover title).
    html = re.sub(r"<h1>.*?</h1>", "", html, count=1, flags=re.DOTALL)
    # fpdf2 write_html rejects nested tags inside <td>; inline code is
    # already visually distinct enough in tables, so unwrap it.
    html = re.sub(r"</?code(\s[^>]*)?>", "", html)

    def _unwrap_cell(m):
        tag, inner = m.group(1), m.group(2)
        inner = re.sub(r"</?(strong|em|code|a)(\s[^>]*)?>", "", inner)
        return f"<{tag}>{inner}</{tag}>"

    html = re.sub(r"<(td|th)>(.*?)</\1>", _unwrap_cell, html, flags=re.DOTALL)
    pdf.write_html(html)
    out = path.with_suffix(".pdf")
    pdf.output(str(out))
    return str(out)


if __name__ == "__main__":
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(2)
    for arg in sys.argv[1:]:
        print(render(arg))
