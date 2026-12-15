"""Turns an uploaded CSV or Excel workbook into an SQLite database (one table per CSV / sheet)."""

import csv
import datetime
import io
import re
import sqlite3
from pathlib import Path

from django.conf import settings
from openpyxl import load_workbook

from api.errors import AppError

MAX_TABLES = 20
MAX_COLUMNS = 200
MAX_TOTAL_ROWS = 200_000
CSV_EXTENSIONS = {".csv", ".tsv", ".txt"}
EXCEL_EXTENSIONS = {".xlsx", ".xlsm"}
DATE_FORMATS = ("%Y-%m-%d", "%d/%m/%Y", "%m/%d/%Y", "%d-%m-%Y", "%Y/%m/%d", "%d.%m.%Y")
DATETIME_FORMATS = ("%Y-%m-%d %H:%M:%S", "%Y-%m-%dT%H:%M:%S", "%d/%m/%Y %H:%M", "%Y-%m-%d %H:%M")


def build_database(file_name, data):
    """Return (sqlite bytes, [{"name", "rows", "columns"}]) for an uploaded file."""
    if len(data) > settings.MAX_UPLOAD_MB * 1024 * 1024:
        raise AppError(f"The file is too large (maximum {settings.MAX_UPLOAD_MB} MB).")
    extension = Path(file_name).suffix.lower()
    if extension in CSV_EXTENSIONS:
        sheets = [(Path(file_name).stem, _read_csv(data))]
    elif extension in EXCEL_EXTENSIONS:
        sheets = _read_excel(data)
    else:
        raise AppError("Upload a .csv or .xlsx file.")

    sheets = [(name, rows) for name, rows in sheets if rows and any(cell not in (None, "") for cell in rows[0])]
    if not sheets:
        raise AppError("The file has no data. The first row must hold the column names.")
    if len(sheets) > MAX_TABLES:
        raise AppError(f"The workbook has too many sheets (maximum {MAX_TABLES}).")
    if sum(len(rows) - 1 for _, rows in sheets) > MAX_TOTAL_ROWS:
        raise AppError(f"The file has too many rows (maximum {MAX_TOTAL_ROWS:,}).")

    conn = sqlite3.connect(":memory:")
    summary = []
    used_names = set()
    for sheet_name, rows in sheets:
        table = _unique(_identifier(sheet_name, "table"), used_names)
        columns, types, values = _prepare(rows)
        column_sql = ", ".join(f'"{c}" {t}' for c, t in zip(columns, types))
        conn.execute(f'CREATE TABLE "{table}" ({column_sql})')
        placeholders = ", ".join("?" for _ in columns)
        conn.executemany(f'INSERT INTO "{table}" VALUES ({placeholders})', values)
        summary.append({"name": table, "rows": len(values), "columns": len(columns)})
    conn.commit()
    return conn.serialize(), summary


def _read_csv(data):
    text = data.decode("utf-8-sig", errors="replace")
    try:
        dialect = csv.Sniffer().sniff(text[:20000], delimiters=",;\t|")
    except csv.Error:
        dialect = csv.excel
    return [row for row in csv.reader(io.StringIO(text), dialect) if any(cell.strip() for cell in row)]


def _read_excel(data):
    try:
        workbook = load_workbook(io.BytesIO(data), read_only=True, data_only=True)
    except Exception:
        raise AppError("The Excel file could not be read. Save it as .xlsx and try again.") from None
    sheets = []
    for sheet in workbook.worksheets:
        rows = [list(row) for row in sheet.iter_rows(values_only=True) if any(v not in (None, "") for v in row)]
        sheets.append((sheet.title, rows))
    workbook.close()
    return sheets


def _prepare(rows):
    header = rows[0]
    width = min(max(len(r) for r in rows), MAX_COLUMNS)
    used = set()
    columns = [
        _unique(_identifier(str(header[i]) if i < len(header) and header[i] not in (None, "") else "", f"column_{i + 1}"), used)
        for i in range(width)
    ]
    body = [[(row[i] if i < len(row) else None) for i in range(width)] for row in rows[1:]]
    types = []
    for i in range(width):
        kind = _column_kind([row[i] for row in body])
        types.append(kind)
        for row in body:
            row[i] = _convert(row[i], kind)
    return columns, types, body


def _column_kind(values):
    present = [v for v in values if v not in (None, "")]
    if not present:
        return "TEXT"
    if all(_as_int(v) is not None for v in present):
        return "INTEGER"
    if all(_as_float(v) is not None for v in present):
        return "REAL"
    if all(_as_date(v) is not None for v in present):
        return "DATE"
    return "TEXT"


def _convert(value, kind):
    if value in (None, ""):
        return None
    if kind == "INTEGER":
        return _as_int(value)
    if kind == "REAL":
        return _as_float(value)
    if kind == "DATE":
        return _as_date(value)
    if isinstance(value, (datetime.date, datetime.datetime)):
        return value.isoformat()
    return str(value).strip()


def _as_int(value):
    if isinstance(value, bool):
        return None
    if isinstance(value, int):
        return value
    if isinstance(value, float):
        return int(value) if value.is_integer() else None
    text = str(value).strip().replace(",", "")
    return int(text) if re.fullmatch(r"-?\d{1,18}", text) else None


def _as_float(value):
    if isinstance(value, bool):
        return None
    if isinstance(value, (int, float)):
        return float(value)
    text = str(value).strip().replace(",", "")
    try:
        return float(text) if re.fullmatch(r"-?\d*\.?\d+(e-?\d+)?", text, re.I) else None
    except ValueError:
        return None


def _as_date(value):
    """ISO text for dates (YYYY-MM-DD, or with time) so SQLite date functions work on them."""
    if isinstance(value, datetime.datetime):
        return value.isoformat(sep=" ") if value.time() != datetime.time() else value.date().isoformat()
    if isinstance(value, datetime.date):
        return value.isoformat()
    text = str(value).strip()
    for fmt in DATETIME_FORMATS:
        try:
            return datetime.datetime.strptime(text, fmt).isoformat(sep=" ")
        except ValueError:
            pass
    for fmt in DATE_FORMATS:
        try:
            return datetime.datetime.strptime(text, fmt).date().isoformat()
        except ValueError:
            pass
    return None


def _identifier(text, fallback):
    name = re.sub(r"[^0-9a-zA-Z]+", "_", text.strip()).strip("_").lower()[:60]
    if not name:
        return fallback
    return f"t_{name}" if name[0].isdigit() else name


def _unique(name, used):
    candidate, n = name, 2
    while candidate.lower() in used:
        candidate, n = f"{name}_{n}", n + 1
    used.add(candidate.lower())
    return candidate
