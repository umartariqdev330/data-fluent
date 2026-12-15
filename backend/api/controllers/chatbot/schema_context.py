"""Turns schema metadata into compact prompt text: names, types, relationships and the user's own
table/column descriptions. Never data values."""

import re

DEFAULT_PROMPT_TABLES = 40


def render_schema(schema, question, limit=DEFAULT_PROMPT_TABLES):
    if "collections" in schema:
        items = _most_relevant(schema["collections"], question, lambda c: [f["name"] for f in c["fields"]], limit)
        return "\n".join(_render_collection(c) for c in items) or "(no collections found)"
    items = _most_relevant(schema["tables"], question, lambda t: [c["name"] for c in t["columns"]], limit)
    return "\n".join(_render_table(t) for t in items) or "(no tables found)"


def _clean(text):
    """Descriptions on one line, without comment markers (older saved ones weren't cleaned)."""
    return " ".join(str(text or "").replace("/*", " ").replace("*/", " ").split())


def _render_table(table):
    foreign_keys = {fk["column"]: fk["references"] for fk in table.get("foreign_keys", [])}
    columns = []
    for col in table.get("columns", []):
        parts = [col["name"], col["type"]]
        if col.get("primary_key"):
            parts.append("PK")
        if col["name"] in foreign_keys:
            parts.append(f"FK->{foreign_keys[col['name']]}")
        desc = _clean(col.get("description"))
        if desc:
            parts.append(f"/* {desc} */")
        columns.append(" ".join(parts))
    table_desc = _clean(table.get("description"))
    desc_str = f" -- {table_desc}" if table_desc else ""
    return f"TABLE {table['name']}{desc_str} ({', '.join(columns)})"


def _render_collection(collection):
    fields = []
    for f in collection.get("fields", []):
        types_str = "|".join(f.get("types", []))
        desc = _clean(f.get("description"))
        desc_str = f" /* {desc} */" if desc else ""
        fields.append(f"{f['name']}:{types_str}{desc_str}")
    fields_str = ", ".join(fields)
    coll_desc = _clean(collection.get("description"))
    desc_str = f" -- {coll_desc}" if coll_desc else ""
    return f"COLLECTION {collection['name']}{desc_str} ({fields_str})"


def _most_relevant(items, question, field_names, limit):
    """Small schemas are sent whole; large ones are trimmed to the tables that best match the question."""
    if len(items) <= limit:
        return items
    words = set(_tokens(question))

    def score(item):
        name_hits = len(words & set(_tokens(item.get("name", ""))))
        desc_hits = len(words & set(_tokens(_clean(item.get("description")))))
        field_hits = sum(1 for name in field_names(item) if words & set(_tokens(name)))
        cols = item.get("columns", []) or item.get("fields", [])
        field_desc_hits = sum(1 for c in cols if words & set(_tokens(_clean(c.get("description")))))
        return name_hits * 5 + desc_hits * 4 + field_hits * 2 + field_desc_hits

    return sorted(items, key=score, reverse=True)[:limit]


def _tokens(text):
    tokens = re.findall(r"[a-z0-9]+", re.sub(r"([a-z])([A-Z])", r"\1 \2", text).lower())
    # Treat simple plurals as matches ("products" ~ "product").
    return tokens + [t[:-1] for t in tokens if t.endswith("s") and len(t) > 3]
