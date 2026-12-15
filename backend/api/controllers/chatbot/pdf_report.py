"""Branded PDF report for one answer (same content as the Excel report): logo, summary, findings,
actions, charts and the first rows of data."""

import io
import json

from django.utils import timezone
from reportlab.graphics.charts.barcharts import VerticalBarChart
from reportlab.graphics.charts.linecharts import HorizontalLineChart
from reportlab.graphics.charts.piecharts import Pie
from reportlab.graphics.shapes import Drawing, String
from reportlab.lib import colors
from reportlab.lib.enums import TA_LEFT
from reportlab.lib.pagesizes import A4, landscape
from reportlab.lib.styles import ParagraphStyle, getSampleStyleSheet
from reportlab.lib.units import mm
from reportlab.platypus import Image, KeepTogether, Paragraph, SimpleDocTemplate, Spacer, Table, TableStyle
from xml.sax.saxutils import escape

from api.brand import APP_NAME, REPORT_FOOTER, report_filename

from .excel_report import LOGO, ReportContent, _finding_text
from .insights import build_visuals

BRAND = colors.HexColor("#EA580C")
MUTED = colors.HexColor("#78716C")
BAND = colors.HexColor("#FFF7ED")
LINE = colors.HexColor("#F2E4D8")
PALETTE = [colors.HexColor(c) for c in ("#EA580C", "#F59E0B", "#DC2626", "#16A34A", "#A16207", "#FB923C", "#9A3412")]
MAX_TABLE_ROWS = 50
MAX_TABLE_COLUMNS = 8


def build_report_pdf(message):
    """Return (filename, pdf bytes) for an assistant message that has results."""
    content = ReportContent.from_message(message)
    return report_filename(content.file_stamp(), "pdf"), build_pdf(content)


def build_pdf(content):
    buffer = io.BytesIO()
    doc = SimpleDocTemplate(
        buffer,
        pagesize=landscape(A4),
        leftMargin=16 * mm,
        rightMargin=16 * mm,
        topMargin=14 * mm,
        bottomMargin=14 * mm,
        title=content.title,
        author=APP_NAME,
    )
    styles = _styles()
    story = _header(content, styles)
    story += _details(content, styles)

    insights = content.insights or {}
    story += _section("Summary", [content.summary or "—"], styles)
    findings = [_finding_text(f) for f in insights.get("key_findings", [])]
    if findings:
        story += _section("Key findings", [f"{i}. {f}" for i, f in enumerate(findings, 1)], styles)
    actions = insights.get("recommended_actions") or []
    if actions:
        story += _section("Recommended actions", [f"• {a}" for a in actions], styles)

    charts = [c for c in (_chart(v) for v in build_visuals(content.result)) if c is not None]
    if charts:
        story.append(Paragraph("Visualizations", styles["h2"]))
        rows = [charts[i:i + 2] for i in range(0, len(charts), 2)]
        story.append(Table(rows, hAlign="LEFT"))
        story.append(Spacer(1, 6 * mm))

    story += _data_table(content.result, styles)
    if content.query:
        story += _section("Query used", [content.query], styles, mono=True)

    doc.build(story, onFirstPage=_footer, onLaterPages=_footer)
    return buffer.getvalue()


def _styles():
    base = getSampleStyleSheet()
    return {
        "title": ParagraphStyle("title", parent=base["Title"], textColor=BRAND, alignment=TA_LEFT, fontSize=22),
        "subtitle": ParagraphStyle("subtitle", parent=base["Normal"], textColor=MUTED, fontSize=10),
        "h2": ParagraphStyle("h2", parent=base["Heading2"], textColor=BRAND, fontSize=13, spaceBefore=8, spaceAfter=4),
        "body": ParagraphStyle("body", parent=base["Normal"], fontSize=10, leading=14),
        "label": ParagraphStyle("label", parent=base["Normal"], fontSize=9, textColor=MUTED),
        "cell": ParagraphStyle("cell", parent=base["Normal"], fontSize=8, leading=10),
        "head": ParagraphStyle("head", parent=base["Normal"], fontSize=8, leading=10, textColor=colors.white),
        "mono": ParagraphStyle("mono", parent=base["Code"], fontSize=8, leading=10),
    }


def _header(content, styles):
    title = [Paragraph(escape(content.title), styles["title"]),
             Paragraph("Answers from your database, in plain English", styles["subtitle"])]
    if LOGO.exists():
        table = Table([[Image(str(LOGO), width=16 * mm, height=16 * mm), title]], colWidths=[20 * mm, None])
    else:
        table = Table([[title]])
    table.setStyle(TableStyle([("VALIGN", (0, 0), (-1, -1), "MIDDLE"), ("LINEBELOW", (0, 0), (-1, 0), 2, BRAND)]))
    return [table, Spacer(1, 5 * mm)]


def _details(content, styles):
    result = content.result
    rows = [
        ("Question", content.question),
        ("Database", content.database),
        ("Records", f"{result['row_count']}" + (" (limited)" if result.get("truncated") else "")),
        ("Answered by", APP_NAME),
        ("Generated", timezone.localtime(timezone.now()).strftime("%d %b %Y, %H:%M")),
    ]
    data = [[Paragraph(label, styles["label"]), Paragraph(escape(str(value)), styles["body"])]
            for label, value in rows if value]
    table = Table(data, colWidths=[35 * mm, None], hAlign="LEFT")
    table.setStyle(TableStyle([("VALIGN", (0, 0), (-1, -1), "TOP"), ("BOTTOMPADDING", (0, 0), (-1, -1), 3)]))
    return [table, Spacer(1, 3 * mm)]


def _section(title, lines, styles, mono=False):
    style = styles["mono"] if mono else styles["body"]
    items = [Paragraph(escape(title), styles["h2"])]
    items += [Paragraph(escape(str(line)).replace("\n", "<br/>"), style) for line in lines]
    return [KeepTogether(items), Spacer(1, 2 * mm)]


def _data_table(result, styles):
    columns = result["columns"][:MAX_TABLE_COLUMNS]
    rows = result["rows"][:MAX_TABLE_ROWS]
    if not columns:
        return []
    header = [Paragraph(f"<b>{escape(str(c))}</b>", styles["head"]) for c in columns]
    body = [[Paragraph(escape(_text(row[i]))[:200], styles["cell"]) for i in range(len(columns))] for row in rows]
    table = Table([header] + body, repeatRows=1, hAlign="LEFT")
    table.setStyle(TableStyle([
        ("BACKGROUND", (0, 0), (-1, 0), BRAND),
        ("TEXTCOLOR", (0, 0), (-1, 0), colors.white),
        ("ROWBACKGROUNDS", (0, 1), (-1, -1), [colors.white, BAND]),
        ("GRID", (0, 0), (-1, -1), 0.25, LINE),
        ("VALIGN", (0, 0), (-1, -1), "TOP"),
    ]))
    note = []
    hidden = []
    if len(result["rows"]) > MAX_TABLE_ROWS:
        hidden.append(f"first {MAX_TABLE_ROWS} of {result['row_count']} rows")
    if len(result["columns"]) > MAX_TABLE_COLUMNS:
        hidden.append(f"first {MAX_TABLE_COLUMNS} of {len(result['columns'])} columns")
    if hidden:
        note = [Paragraph(f"Showing the {' and '.join(hidden)}. Download Excel for everything.", styles["label"])]
    return [Paragraph("Data", styles["h2"]), table, *note, Spacer(1, 4 * mm)]


def _chart(visual):
    """A reportlab drawing for a bar, line or pie visual (KPI tiles become a small table)."""
    width, height = 120 * mm, 70 * mm
    drawing = Drawing(width, height)
    drawing.add(String(0, height - 10, visual["title"][:70], fontSize=10, fillColor=BRAND))
    kind = visual["type"]
    if kind == "kpi":
        items = visual.get("items", [])[:4]
        if not items:
            return None
        for i, item in enumerate(items):
            x = i * (width / len(items))
            drawing.add(String(x, height - 35, _short(item["value"]), fontSize=16, fillColor=BRAND))
            drawing.add(String(x, height - 50, str(item["label"])[:22], fontSize=8, fillColor=MUTED))
        return drawing

    labels = [str(label)[:14] for label in visual.get("labels", [])][:12]
    values = [float(v or 0) for v in visual.get("values", [])][: len(labels)]
    if not labels:
        return None
    if kind == "pie":
        pie = Pie()
        pie.x, pie.y, pie.width, pie.height = 10, 5, height - 30, height - 30
        pie.data, pie.labels = values, labels
        for i in range(len(values)):
            pie.slices[i].fillColor = PALETTE[i % len(PALETTE)]
            pie.slices[i].strokeColor = colors.white
        pie.slices.fontSize = 7
        drawing.add(pie)
        return drawing
    chart = HorizontalLineChart() if kind == "line" else VerticalBarChart()
    chart.x, chart.y, chart.width, chart.height = 30, 25, width - 40, height - 45
    chart.data = [values]
    chart.categoryAxis.categoryNames = labels
    chart.categoryAxis.labels.fontSize = 7
    chart.categoryAxis.labels.angle = 30 if len(labels) > 5 else 0
    chart.categoryAxis.labels.boxAnchor = "ne" if len(labels) > 5 else "n"
    chart.valueAxis.labels.fontSize = 7
    chart.valueAxis.valueMin = min(0, min(values))
    if kind == "line":
        chart.lines[0].strokeColor = BRAND
        chart.lines[0].strokeWidth = 2
    else:
        chart.bars[0].fillColor = BRAND
        chart.bars[0].strokeColor = BRAND
    drawing.add(chart)
    return drawing


def _footer(canvas, doc):
    canvas.saveState()
    canvas.setFont("Helvetica", 8)
    canvas.setFillColor(MUTED)
    canvas.drawString(16 * mm, 8 * mm, REPORT_FOOTER)
    canvas.drawRightString(doc.pagesize[0] - 16 * mm, 8 * mm, f"Page {doc.page}")
    canvas.restoreState()


def _text(value):
    if value is None:
        return ""
    if isinstance(value, (dict, list)):
        return json.dumps(value, ensure_ascii=False)
    return str(value)


def _short(value):
    try:
        number = float(value)
    except (TypeError, ValueError):
        return str(value)
    for size, suffix in ((1e9, "B"), (1e6, "M"), (1e3, "K")):
        if abs(number) >= size:
            return f"{number / size:.1f}{suffix}"
    return f"{number:,.0f}" if number == int(number) else f"{number:,.2f}"
