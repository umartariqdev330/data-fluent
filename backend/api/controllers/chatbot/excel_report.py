"""Branded reports for one answer: Excel (report sheet with logo, data sheet, native charts).

The same `ReportContent` feeds the Excel and PDF builders, whether it comes from a chat answer,
a scheduled report or a cross-database query.
"""

import io
import json
from dataclasses import dataclass, field
from datetime import datetime
from pathlib import Path

from django.utils import timezone
from openpyxl import Workbook
from openpyxl.chart import BarChart, LineChart, PieChart, Reference
from openpyxl.drawing.image import Image as XLImage
from openpyxl.styles import Alignment, Border, Font, PatternFill, Side
from openpyxl.utils import get_column_letter

from api.brand import APP_NAME, LOGO_PATH, REPORT_FOOTER, REPORT_TITLE, report_filename

from .insights import _parse_date, build_visuals, rule_based_insights

BRAND = "EA580C"
BRAND_LIGHT = "FFEDD5"
BAND = "FFF7ED"
MUTED = "78716C"
LOGO = LOGO_PATH

WHITE_BOLD = Font(bold=True, color="FFFFFF")
THIN = Side(style="thin", color="F2E4D8")
BORDER = Border(left=THIN, right=THIN, top=THIN, bottom=THIN)


@dataclass
class ReportContent:
    """Everything a branded report shows."""

    result: dict
    question: str = ""
    database: str = ""
    summary: str = ""
    insights: dict = field(default_factory=dict)
    query: str = ""
    title: str = REPORT_TITLE
    created: datetime = field(default_factory=timezone.now)

    @classmethod
    def from_message(cls, message):
        conversation = message.conversation
        question = (
            conversation.messages.filter(role="user", created_at__lte=message.created_at)
            .order_by("-created_at")
            .first()
        )
        insights = message.insights or {}
        return cls(
            result=message.result,
            question=question.content if question else "",
            database=f"{conversation.connection_name} ({engine_name(conversation.db_type)})",
            summary=insights.get("summary") or message.content,
            insights=insights,
            query=message.query,
            created=message.created_at,
        )

    @classmethod
    def for_result(cls, result, title, question, database, query=""):
        """A report for results without a chat answer (scheduled reports): rule-based insights, no AI."""
        insights = rule_based_insights(result)
        return cls(
            result=result, question=question, database=database, summary=insights.get("summary", ""),
            insights=insights, query=query, title=title,
        )

    def file_stamp(self):
        return timezone.localtime(self.created).strftime("%Y%m%d-%H%M")


def build_report(message):
    """Return (filename, xlsx bytes) for an assistant message that has results."""
    content = ReportContent.from_message(message)
    return report_filename(content.file_stamp(), "xlsx"), build_excel(content)


def build_excel(content):
    wb = Workbook()
    wb.properties.creator = APP_NAME
    wb.properties.title = content.title
    report = wb.active
    report.title = "Report"
    data = wb.create_sheet("Data")
    chart_data = wb.create_sheet("Chart data")

    _write_data(data, content.result)
    charts = _write_charts(chart_data, build_visuals(content.result))
    _write_report(report, content, charts)

    stream = io.BytesIO()
    wb.save(stream)
    return stream.getvalue()


# --- Report sheet ----------------------------------------------------------------------------

def _write_report(ws, content, charts):
    result = content.result
    ws.sheet_view.showGridLines = False
    ws.column_dimensions["A"].width = 3
    ws.column_dimensions["B"].width = 22
    for col in "CDEFGHIJ":
        ws.column_dimensions[col].width = 14

    if LOGO.exists():
        logo = XLImage(str(LOGO))
        logo.width = logo.height = 64
        ws.add_image(logo, "B2")
    ws["C2"] = content.title
    ws["C2"].font = Font(size=20, bold=True, color=BRAND)
    ws["C3"] = "Answers from your database, in plain English"
    ws["C3"].font = Font(size=11, color=MUTED)
    for col in range(2, 11):
        ws.cell(row=6, column=col).fill = PatternFill("solid", fgColor=BRAND)
    ws.row_dimensions[6].height = 6

    details = [
        ("Question", content.question),
        ("Database", content.database),
        ("Records", f"{result['row_count']}" + (" (limited)" if result.get("truncated") else "")),
        ("Answered by", APP_NAME),
        ("Generated", timezone.localtime(timezone.now()).strftime("%d %b %Y, %H:%M")),
    ]
    row = 8
    for label, value in details:
        if not value:
            continue
        _label(ws, row, label)
        ws.cell(row=row, column=3, value=value).alignment = Alignment(wrap_text=True, vertical="top")
        ws.merge_cells(start_row=row, start_column=3, end_row=row, end_column=10)
        row += 1

    insights = content.insights or {}
    row = _section(ws, row + 1, "Summary", [content.summary or "—"])
    findings = [_finding_text(f) for f in insights.get("key_findings", [])]
    row = _section(ws, row, "Key findings", [f"{i}.  {f}" for i, f in enumerate(findings, 1)] or ["—"])
    actions = insights.get("recommended_actions") or []
    if actions:
        row = _section(ws, row, "Recommended actions", [f"•  {a}" for a in actions])

    if content.query:
        row = _section(ws, row, "Query used", [content.query], mono=True)

    if charts:
        _heading(ws, row, "Visuals")
        row += 1
        for i, chart in enumerate(charts):
            chart.width, chart.height = 16, 8
            ws.add_chart(chart, f"{'B' if i % 2 == 0 else 'G'}{row + (i // 2) * 17}")
        row += ((len(charts) + 1) // 2) * 17

    footer = ws.cell(row=row + 1, column=2, value=f"{REPORT_FOOTER} · Full data on the 'Data' sheet")
    footer.font = Font(italic=True, size=9, color=MUTED)

    ws.page_setup.orientation = "landscape"
    ws.page_setup.fitToWidth = 1
    ws.sheet_properties.pageSetUpPr.fitToPage = True

def _label(ws, row, text):
    cell = ws.cell(row=row, column=2, value=text)
    cell.font = Font(bold=True, color=MUTED)
    cell.alignment = Alignment(vertical="top")


def _heading(ws, row, text):
    cell = ws.cell(row=row, column=2, value=text)
    cell.font = Font(size=13, bold=True, color=BRAND)
    for col in range(2, 11):
        ws.cell(row=row, column=col).border = Border(bottom=Side(style="medium", color=BRAND))


def _section(ws, row, title, lines, mono=False):
    _heading(ws, row, title)
    row += 1
    for line in lines:
        cell = ws.cell(row=row, column=2, value=line)
        cell.alignment = Alignment(wrap_text=True, vertical="top")
        if mono:
            cell.font = Font(name="Consolas", size=9)
        ws.merge_cells(start_row=row, start_column=2, end_row=row, end_column=10)
        ws.row_dimensions[row].height = max(18, 15 * (len(str(line)) // 110 + 1 + str(line).count("\n")))
        row += 1
    return row + 1


# --- Data sheet --------------------------------------------------------------------------------

def _write_data(ws, result):
    columns, rows = result["columns"], result["rows"]
    ws.freeze_panes = "A2"
    for col, name in enumerate(columns, start=1):
        cell = ws.cell(row=1, column=col, value=name)
        cell.font = WHITE_BOLD
        cell.fill = PatternFill("solid", fgColor=BRAND)
        cell.alignment = Alignment(horizontal="center", vertical="center")
        cell.border = BORDER
    ws.row_dimensions[1].height = 22

    widths = [len(str(name)) + 2 for name in columns]
    for r, row in enumerate(rows, start=2):
        for c, value in enumerate(row, start=1):
            cell = ws.cell(row=r, column=c, value=_excel_value(value))
            cell.border = BORDER
            if isinstance(cell.value, datetime):
                cell.number_format = "yyyy-mm-dd hh:mm"
            elif isinstance(value, float):
                cell.number_format = "#,##0.00"
            elif isinstance(value, int) and not isinstance(value, bool):
                cell.number_format = "#,##0"
            if r % 2 == 0:
                cell.fill = PatternFill("solid", fgColor=BAND)
            widths[c - 1] = max(widths[c - 1], min(len(str(value)) + 2, 50))
    for c, width in enumerate(widths, start=1):
        ws.column_dimensions[get_column_letter(c)].width = max(10, width)
    if columns:
        ws.auto_filter.ref = f"A1:{get_column_letter(len(columns))}{max(len(rows) + 1, 1)}"


def _excel_value(value):
    if isinstance(value, (dict, list)):
        return json.dumps(value, ensure_ascii=False)
    if isinstance(value, str):
        parsed = _parse_date(value)
        if parsed:
            return parsed.replace(tzinfo=None)
        if value[:1] in ("=", "+", "-", "@"):
            return "'" + value  # text from the database must never run as a formula
    return value


# --- Charts ----------------------------------------------------------------------------------

def _write_charts(ws, visuals):
    """Write each chart's labels/values to the helper sheet and build native Excel charts from them."""
    charts, row = [], 1
    for visual in visuals:
        if visual["type"] == "kpi":
            labels = [item["label"] for item in visual["items"]]
            values = [item["value"] for item in visual["items"]]
        else:
            labels, values = visual["labels"], visual["values"]
        if not labels:
            continue
        ws.cell(row=row, column=1, value=visual["title"]).font = Font(bold=True, color=BRAND)
        ws.cell(row=row + 1, column=1, value="Label").font = Font(bold=True)
        ws.cell(row=row + 1, column=2, value=visual.get("value_label", "Value")).font = Font(bold=True)
        for i, (label, value) in enumerate(zip(labels, values)):
            ws.cell(row=row + 2 + i, column=1, value=str(label))
            ws.cell(row=row + 2 + i, column=2, value=value)
        first, last = row + 2, row + 1 + len(labels)
        if visual["type"] != "kpi":
            charts.append(_chart(ws, visual, row + 1, first, last))
        row = last + 3
    ws.column_dimensions["A"].width = 28
    ws.column_dimensions["B"].width = 16
    return charts


def _chart(ws, visual, header_row, first, last):
    kind = visual["type"]
    chart = PieChart() if kind == "pie" else LineChart() if kind == "line" else BarChart()
    chart.title = visual["title"]
    data = Reference(ws, min_col=2, min_row=header_row, max_row=last)
    labels = Reference(ws, min_col=1, min_row=first, max_row=last)
    chart.add_data(data, titles_from_data=True)
    chart.set_categories(labels)
    if kind == "pie":
        return chart
    chart.legend = None
    chart.y_axis.title = visual.get("value_label")
    chart.y_axis.majorGridlines = None
    series = chart.series[0]
    if kind == "bar":
        series.graphicalProperties.solidFill = BRAND
        series.graphicalProperties.line.solidFill = BRAND
    else:
        series.graphicalProperties.line.solidFill = BRAND
        series.graphicalProperties.line.width = 28000
        series.smooth = False
    return chart


def engine_name(db_type):
    return {
        "mysql": "MySQL", "postgresql": "PostgreSQL", "mssql": "SQL Server", "mongodb": "MongoDB", "file": "CSV/Excel",
    }.get(db_type, db_type)


def _finding_text(finding):
    """Findings are {"title", "detail"}; older answers stored plain strings."""
    if isinstance(finding, dict):
        return f"{finding.get('title', '')}: {finding.get('detail', '')}".strip(": ")
    return str(finding)
