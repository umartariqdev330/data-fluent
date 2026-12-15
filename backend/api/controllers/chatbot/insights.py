"""Describes a query result: column profile, chart choices, and rule-based findings.

Everything here runs on the server. Only `stats_for_ai()` produces something that may be sent
to the LLM, and only when the user has turned on AI insights. It contains aggregates and the
most common values of low-cardinality columns, never raw rows, IDs or free-text values.
"""

import re
from collections import Counter, defaultdict
from datetime import datetime

MAX_CATEGORIES = 30  # a text column with more distinct values is treated as free text
TOP_VALUES = 5
OBJECT_ID = re.compile(r"^[0-9a-f]{24}$")
EMAIL = re.compile(r"^[^@\s]+@[^@\s]+$")
# Column names whose values may identify a person; their values are never sent to the AI.
SENSITIVE_NAME = re.compile(
    r"(^|_)(name|first_?name|last_?name|full_?name|user_?name|email|phone|mobile|address|cnic|ssn|passport|dob)($|_)",
    re.IGNORECASE,
)


# --- Profiling ------------------------------------------------------------------------------

def profile_result(result):
    """Classify every column and compute simple statistics."""
    columns, rows = result.get("columns", []), result.get("rows", [])
    profile = {"row_count": len(rows), "columns": []}
    for index, name in enumerate(columns):
        values = [row[index] for row in rows if index < len(row) and row[index] is not None]
        profile["columns"].append({"name": name, **_column_stats(name, values, len(rows))})
    return profile


def _column_stats(name, values, row_count):
    kind = _kind(name, values)
    stats = {"kind": kind, "non_null": len(values), "sensitive": kind == "personal" or bool(SENSITIVE_NAME.search(name))}
    if kind == "numeric":
        stats.update(sum=_round(sum(values)), avg=_round(sum(values) / len(values)),
                     min=_round(min(values)), max=_round(max(values)))
    elif kind == "date":
        dates = sorted(_parse_date(v) for v in values)
        stats.update(min=dates[0].isoformat(), max=dates[-1].isoformat())
    elif kind == "text":
        counts = Counter(values)
        stats["distinct"] = len(counts)
        if len(counts) <= MAX_CATEGORIES:
            # Repeated values (city, status) are categories; one value per row (a grouped result) are labels.
            stats["kind"] = "category" if len(counts) < max(2, row_count * 0.8) else "label"
            stats["top"] = [[value, count] for value, count in counts.most_common(TOP_VALUES)]
    return stats


def _kind(name, values):
    if not values:
        return "empty"
    lowered = name.lower()
    if lowered in ("_id", "id") or lowered.endswith("_id") or all(isinstance(v, str) and OBJECT_ID.match(v) for v in values):
        return "id"
    if all(isinstance(v, (int, float)) and not isinstance(v, bool) for v in values):
        return "numeric"
    if all(isinstance(v, str) for v in values):
        if all(_parse_date(v) for v in values):
            return "date"
        if any(EMAIL.match(v) for v in values):
            return "personal"  # never charted or shared
        return "text"
    return "other"


def _parse_date(value):
    if not isinstance(value, str) or len(value) < 8 or not value[:4].isdigit():
        return None
    try:
        return datetime.fromisoformat(value.replace("Z", "+00:00"))
    except ValueError:
        return None


def _round(value):
    return round(value, 2) if isinstance(value, float) else value


def _first(profile, kind, exclude=()):
    return next((c for c in profile["columns"] if c["kind"] == kind and c["name"] not in exclude), None)


# --- Visuals ---------------------------------------------------------------------------------

def build_visuals(result, limit=3):
    """Pick up to `limit` charts that suit the shape of the data (the table is always shown separately)."""
    rows, columns = result.get("rows", []), result.get("columns", [])
    if not rows:
        return []
    profile = profile_result(result)
    index = {name: i for i, name in enumerate(columns)}
    measure = _first(profile, "numeric")
    label = _first(profile, "category") or (_first(profile, "label") if measure else None)
    date = _first(profile, "date")
    second_label = _first(profile, "category", exclude=(label["name"],) if label else ())

    def column(col):
        return [row[index[col["name"]]] for row in rows]

    candidates = []
    if len(rows) == 1 or not (label or date or measure):
        candidates.append(_kpi(profile, measure))
    if label and measure:
        candidates.append(_grouped_bar(column(label), column(measure), label["name"], measure["name"]))
    if date:
        candidates.append(_timeline(column(date), column(measure) if measure else None, date["name"],
                                    measure["name"] if measure else None))
    if label and label["distinct"] <= 8:
        if label["kind"] == "label":  # one row per group: share of the measure
            candidates.append(_pie(column(label), label["name"], column(measure), measure["name"]))
        else:
            candidates.append(_pie(column(label), label["name"]))
    if label and label["kind"] == "category":
        candidates.append(_count_bar(column(label), label["name"]))
    if measure and len(rows) >= 5:
        candidates.append(_histogram(column(measure), measure["name"]))
    if second_label:
        candidates.append(_count_bar(column(second_label), second_label["name"]))
    candidates.append(_kpi(profile, measure))

    chosen, seen = [], set()
    for chart in candidates:
        key = (chart["type"], chart["title"])
        if chart.get("labels") == [] or key in seen:
            continue
        seen.add(key)
        chosen.append(chart)
        if len(chosen) == limit:
            break
    return chosen


def _top(pairs, n=10):
    return sorted(pairs, key=lambda p: p[1], reverse=True)[:n]


def _grouped_bar(labels, values, label_name, value_name):
    totals = defaultdict(float)
    for label, value in zip(labels, values):
        if label is not None and isinstance(value, (int, float)):
            totals[str(label)] += value
    top = _top(totals.items())
    return {"type": "bar", "title": f"{_title(value_name)} by {_title(label_name)}",
            "labels": [p[0] for p in top], "values": [_round(p[1]) for p in top], "value_label": _title(value_name)}


def _count_bar(labels, label_name):
    top = _top(Counter(str(v) for v in labels if v is not None).items())
    return {"type": "bar", "title": f"Records by {_title(label_name)}",
            "labels": [p[0] for p in top], "values": [p[1] for p in top], "value_label": "Records"}


def _pie(labels, label_name, values=None, value_name=None):
    if values is None:
        counts = Counter(str(v) for v in labels if v is not None).most_common()
        metric = "Records"
    else:
        counts = _top(((str(l), v) for l, v in zip(labels, values) if isinstance(v, (int, float))), n=8)
        metric = _title(value_name)
    title = f"Share of {metric.lower()} by {_title(label_name)}" if values else f"Share by {_title(label_name)}"
    return {"type": "pie", "title": title,
            "labels": [c[0] for c in counts], "values": [_round(c[1]) for c in counts], "value_label": metric}


def _timeline(dates, values, date_name, value_name):
    parsed = [(_parse_date(d), v) for d, v in zip(dates, values or [None] * len(dates)) if _parse_date(d)]
    span = (max(p[0] for p in parsed) - min(p[0] for p in parsed)).days if parsed else 0
    fmt, unit = ("%Y-%m", "month") if span > 60 else ("%Y-%m-%d", "day")
    buckets = defaultdict(float)
    for when, value in parsed:
        buckets[when.strftime(fmt)] += value if isinstance(value, (int, float)) else 1
    keys = sorted(buckets)
    metric = _title(value_name) if value_name else "Records"
    return {"type": "line", "title": f"{metric} per {unit} ({_title(date_name)})",
            "labels": keys, "values": [_round(buckets[k]) for k in keys], "value_label": metric}


def _histogram(values, name, bins=5):
    numbers = [v for v in values if isinstance(v, (int, float))]
    low, high = min(numbers), max(numbers)
    if low == high:
        return {"type": "bar", "title": f"{_title(name)} distribution", "labels": [], "values": []}
    width = (high - low) / bins
    counts = [0] * bins
    for v in numbers:
        counts[min(int((v - low) / width), bins - 1)] += 1
    labels = [f"{_short(low + i * width)}–{_short(low + (i + 1) * width)}" for i in range(bins)]
    return {"type": "bar", "title": f"{_title(name)} distribution", "labels": labels, "values": counts,
            "value_label": "Records"}


def _kpi(profile, measure):
    items = [{"label": "Records", "value": profile["row_count"]}]
    if measure:
        if profile["row_count"] == 1:
            items = [{"label": _title(measure["name"]), "value": measure["sum"]}]
        else:
            items += [{"label": f"Total {_title(measure['name'])}", "value": measure["sum"]},
                      {"label": f"Average {_title(measure['name'])}", "value": measure["avg"]}]
    return {"type": "kpi", "title": "At a glance", "items": items}


def _title(name):
    """"numberOfOrders" / "number_of_orders" -> "Number of orders"."""
    words = re.sub(r"(?<=[a-z0-9])(?=[A-Z])", " ", name).replace("_", " ")
    return " ".join(words.split()).capitalize()


def _short(value):
    return f"{value:,.0f}" if abs(value) >= 10 else f"{value:.1f}"


# --- Findings --------------------------------------------------------------------------------

def stats_for_ai(result):
    """Aggregates only: no rows, no IDs, and no values from personal or free-text columns."""
    profile = profile_result(result)
    measure = _first(profile, "numeric")
    columns = []
    for col in profile["columns"]:
        if col["kind"] in ("id", "personal", "other", "empty"):
            continue
        if col["kind"] in ("text", "category", "label") and (col["sensitive"] or col["kind"] == "text"):
            columns.append({"name": col["name"], "kind": "text", "distinct": col["distinct"]})
            continue
        entry = {k: v for k, v in col.items() if k != "sensitive"}
        if col["kind"] == "label" and measure:
            # Grouped result: the top groups by the first numeric column (e.g. revenue by status).
            i, j = result["columns"].index(col["name"]), result["columns"].index(measure["name"])
            pairs = [(row[i], row[j]) for row in result["rows"] if isinstance(row[j], (int, float))]
            entry["top"] = [[str(label), _round(value)] for label, value in _top(pairs, TOP_VALUES)]
            entry["top_by"] = measure["name"]
        columns.append(entry)
    return {"row_count": profile["row_count"], "truncated": bool(result.get("truncated")), "columns": columns}


def rule_based_insights(result):
    """A plain summary and findings computed without AI."""
    profile = profile_result(result)
    n = profile["row_count"]
    noun = "record" if n == 1 else "records"
    summary = f"{n} {noun} returned" + (" (limited to the first rows)." if result.get("truncated") else ".")
    leader = _leader(result, profile)
    findings = []
    for col in profile["columns"]:
        name = _title(col["name"])
        if col["kind"] == "category" and col["top"]:
            value, count = col["top"][0]
            findings.append(_finding(f"Most common {name.lower()}", f"{value} appears in {count} of {n} records."))
        elif col["kind"] == "label" and leader:
            findings.append(_finding(f"Highest {_title(leader[2]).lower()}", f"{leader[0]} leads with {leader[1]:,}."))
        elif col["kind"] == "numeric" and n > 1:
            findings.append(_finding(f"{name} range",
                                     f"From {col['min']:,} to {col['max']:,}, averaging {col['avg']:,}."))
        elif col["kind"] == "numeric":
            findings.append(_finding(name, f"{col['sum']:,}."))
        elif col["kind"] == "date" and n > 1:
            findings.append(_finding(f"{name} period", f"From {col['min'][:10]} to {col['max'][:10]}."))
    return {"summary": summary, "key_findings": findings[:4], "recommended_actions": [], "source": "rules"}


def _leader(result, profile):
    """(label, value, measure name) of the top group in a grouped result, if there is one."""
    measure, label = _first(profile, "numeric"), _first(profile, "label")
    if not (measure and label) or label["sensitive"]:
        return None
    i, j = result["columns"].index(label["name"]), result["columns"].index(measure["name"])
    rows = [row for row in result["rows"] if isinstance(row[j], (int, float))]
    if not rows:
        return None
    best = max(rows, key=lambda row: row[j])
    return str(best[i]), _round(best[j]), measure["name"]


def _finding(title, detail):
    return {"title": title, "detail": detail}
