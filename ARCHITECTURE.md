# Architecture

**DataFluent** turns a plain-language question into a validated read-only query, runs it on a database the user connected, and returns rows, charts, and reports. The model proposes a query. The server decides whether it may run.

| Layer | Choice |
|---|---|
| Client | Flutter 3.41 (web, Windows, Android, iOS) |
| API | Django 6.1, Django REST Framework |
| App database | MongoDB via `django-mongodb-backend` |
| Customer data | MySQL, PostgreSQL, SQL Server, MongoDB, or an uploaded CSV/Excel file |
| Model | OpenAI Responses API with `store=false` |

```mermaid
flowchart LR
  UI[Flutter] --> API[Django REST]
  API --> APP[(App MongoDB)]
  API -->|schema, question, prior queries| LLM[OpenAI]
  LLM -->|JSON plan| API
  API -->|validated read-only query| EXT[(Customer database)]
```

The client stores a session token. It does not store database passwords after a connection is saved.

## Question pipeline

```text
question
  → schema text for selected tables only
  → model returns a query or a clarifying question
  → sqlglot or Mongo stage allow-list
  → connector executes with timeout, row cap, and rollback
  → table, charts, optional stats-only insights
```

Result rows are stored on the message document so the user can reopen the answer. They are not sent back to the model. Optional insights, off by default, receive aggregate statistics, and columns whose names look like identifiers are stripped from that payload. `api/tests/test_chatbot.py` asserts that seeded cell values do not appear in the LLM call.

## Modules

Controllers under `backend/api/controllers/`:

| Package | Owns |
|---|---|
| `auth` | Register, login, sessions, password reset, TOTP |
| `connections` | CRUD, test, schema browse, SSH, file import, Fernet encryption |
| `chatbot` | Planning, `query_validator.py`, execution, charts, Excel/PDF |
| `dashboard` | Home stats and pinned charts |
| `reports` | Schedules and execution files |
| `alerts` | Threshold checks on a saved query |
| `sharing` | Public tokens for one answer |
| `team` | Invites and roles |
| `notifications` | In-app notices |
| `admin_panel` | Operator views |
| `app` | Config, feedback, usage |

`backend/api/urls.py` mounts `auth/`, `connections/`, `chat/`, `dashboard/`, `reports/`, `team/`, `admin-panel/`, `share/`, and `app/`. The `alerts` and `notifications` packages contain their own `urls.py` and are not included from that root router. Treat them as present in the tree and unwired until that include exists.

Scheduled reports and alert checks run on an in-process scheduler, or on `run_scheduled_reports --loop`.

## Design choices

- **Validation regenerates SQL from the AST.** `sqlglot` parses the dialect, and the executed text is the regenerated tree, limited to `SELECT` and set operations on allow-listed tables. MongoDB allows `find` and `aggregate` with a stage allow-list. `$out`, `$merge`, and `$where` are rejected.
- **Table selection is an authorization boundary.** Unselected tables are omitted from the schema prompt and rejected by the validator.
- **Credentials are write-only at the API.** Passwords are stored as Fernet ciphertext (`connections/security.py`).
- **File connections are an encrypted local schema**, for a demo that has no server to point at. They join the same planner path.
- **Business data stays on the customer's engine.** The app MongoDB holds accounts, ciphertext, conversations, and workspace objects.

Write SQL from chat is out of scope. The validator's job is to keep it that way.
