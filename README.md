<div align="center">

# 📊 DATAFLUENT
### Chat with your databases in plain English

Connect MySQL, PostgreSQL, SQL Server or MongoDB, ask a question in natural language, and get
back a **validated read-only query**, real rows from **your** database, charts, branded Excel/PDF
reports, scheduled reruns, alerts, and share links — without ever sending query results to the LLM.

![Flutter](https://img.shields.io/badge/Flutter_3.41-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart_3.11-0175C2?logo=dart&logoColor=white)
![Django](https://img.shields.io/badge/Django_6.1-092E20?logo=django&logoColor=white)
![DRF](https://img.shields.io/badge/Django_REST-FF1709?logo=django&logoColor=white)
![MongoDB](https://img.shields.io/badge/MongoDB_App_DB-47A248?logo=mongodb&logoColor=white)
![OpenAI](https://img.shields.io/badge/OpenAI_Responses_API-412991?logo=openai&logoColor=white)

**Natural-language analytics** · Django REST API + Flutter (web, Windows, Android, iOS)

</div>

---

## 📋 Table of Contents

- [About the Project](#-about-the-project)
- [Try It in 60 Seconds](#-try-it-in-60-seconds)
- [Features](#-features)
- [System Architecture](#-system-architecture)
- [Design Decisions](#-design-decisions)
- [Privacy and Security](#-privacy-and-security)
- [Tech Stack](#-tech-stack)
- [Project Structure](#-project-structure)
- [Getting Started](#-getting-started)
- [API Reference](#-api-reference)
- [Tests](#-tests)
- [Notes](#-notes)

---

## 📖 About the Project

Most teams have data in databases they cannot query without SQL, a BI tool, or an engineer in the
loop. Ad-hoc questions stall; exports go stale; and "AI over your data" products often send rows
to a model you do not control.

**DataFluent** closes the loop safely:

1. You **save a connection** (credentials encrypted at rest). You choose which tables or collections
   the assistant may see.
2. You **ask in plain English**. The LLM receives only schema text, your question, and prior
   questions and queries from the same conversation — **never result rows or cell values**.
3. The model returns strict JSON: run a query or ask a clarifying question.
4. The server **validates** the query (read-only, allow-listed tables, dialect-aware parsing) and
   only then executes it on your database with timeouts and row caps.
5. Answers come back as a **table**, optional **charts**, summary and findings (rule-based or
   optional AI over **aggregated stats only**), plus **Excel/PDF export**, **pins**, **scheduled
   reports**, **threshold alerts**, and **public share links** for a single answer.

The LLM proposes; the backend disposes. Nothing runs as raw model output.

---

## ⚡ Try It in 60 Seconds

| Step | What to do |
|:-:|---|
| **1** | Start **MongoDB** locally (`mongodb://localhost:27017`) or point `MONGODB_URI` at Atlas. |
| **2** | `cd backend` → create `.venv`, `pip install -r requirements.txt`, copy `.env.example` to `.env`, set `DJANGO_SECRET_KEY`, `CREDENTIALS_ENCRYPTION_KEY`, and `OPENAI_API_KEY`. |
| **3** | `python manage.py migrate` then `python manage.py runserver 127.0.0.1:8000`. |
| **4** | `cd frontend` → `flutter pub get` → `flutter run -d chrome`. |
| **5** | **Sign up**, add a **read-only** database user in your engine, then **Add connection** and **Test** before saving. |
| **6** | Pick tables the AI may use, open **Chat**, choose the connection, ask e.g. *"Top 10 products by revenue this month"*. |
| **7** | Expand the answer: charts, **Download Excel**, **Pin** to Home, or **Schedule** / **Alert** from the same query. |

Without an OpenAI key the app still runs; chat replies explain that AI is not configured.

---

## ✨ Features

### 🔌 Connections
- **MySQL, PostgreSQL, Microsoft SQL Server, MongoDB** — plus **CSV/Excel upload** into an
  encrypted on-disk schema for quick demos
- **Test before save** and **re-test** saved connections; browse **databases** and **schema**
  (keys, types, foreign keys; MongoDB uses sampled shapes, not row payloads in the LLM path)
- **Table selection** — unselected tables never go to the model and cannot be queried
- **SSH tunnel** support for remote engines; **host allow-listing** blocks metadata IPs and
  (by default) private networks unless `ALLOW_PRIVATE_DB_HOSTS=true`
- **Column descriptions** and glossary terms to steer the model toward your vocabulary

### 💬 Chat
- Multi-turn conversations with **clarifying questions** instead of guessed SQL
- **Synced UI**: executed query, results table/JSON, up to three **auto-picked charts**
  (bar, line, pie, KPI cards)
- **👍 / 👎 feedback** on answers; **history** with reopen and delete
- **AI insights** (off by default): when on, only **statistical profiles** of results go to the
  model — never raw rows or PII-shaped columns

### 📈 Workspace
- **Home dashboard**: greeting, checklist, stats, **pinned charts** from past answers
- **Scheduled reports** (cron-style) with encrypted result files and download history
- **Alerts** on numeric thresholds, evaluated on a schedule from a saved query
- **Share links** — read-only view of one answer for someone without an account
- **Team** invites and roles; **2FA**; sessions list and remote sign-out
- **Usage** tracking and **admin panel** for operators

### 📄 Reports
- Branded **Excel** (Report + Data + Chart sheets) and **PDF** per answer
- Times respect `TIME_ZONE` in `.env` (e.g. `Asia/Karachi`)

---

## 🏗 System Architecture

```mermaid
flowchart LR
    subgraph Client["📱 Flutter"]
        UI[App shell<br/>Chat · Connections · Reports · Home]
        SEC[Secure storage<br/>session token only]
    end

    subgraph API["⚙️ Django REST"]
        AUTH[auth / 2FA / sessions]
        CONN[connections + validators]
        CHAT[chatbot pipeline]
        WS[dashboard · reports · alerts · share]
    end

    subgraph AppDB["💾 MongoDB"]
        M[(Users, tokens,<br/>connections, chats)]
    end

    subgraph External["🗄 Your databases"]
        SQL[(MySQL · Postgres · MSSQL)]
        MONGO[(MongoDB)]
    end

    subgraph OpenAI["🤖 OpenAI"]
        LLM[Responses API<br/>store=false]
    end

    UI <--> AUTH
    UI <--> CONN
    UI <--> CHAT
    UI <--> WS
    AUTH --> M
    CONN --> M
    CHAT --> M
    CHAT -- schema + question + history --> LLM
    LLM -- JSON query plan --> CHAT
    CHAT -- validated read-only query --> SQL
    CHAT -- validated read-only query --> MONGO
    CONN -. credentials .-> SQL
    CONN -. credentials .-> MONGO
```

**The question pipeline**

```
question → schema context (selected tables only) → LLM → {query | clarify}
         → sqlglot / Mongo allow-list validation → connector execute (timeout, row cap, rollback)
         → format answer (+ optional stats-only insights) → Flutter
```

Upload and chat endpoints return quickly; **scheduled reports** and **alert checks** run on an
in-process scheduler (or a dedicated `run_scheduled_reports --loop` worker).

---

## 🎨 Design Decisions

### Results never enter the LLM
The highest-risk mistake in "text-to-SQL" is shipping rows back into the model. DataFluent sends
**questions, schema metadata, and past queries** only. `api/tests/test_chatbot.py` asserts seeded
cell values never appear in LLM calls. Optional insights use **aggregates and top categories**,
with PII-like column names stripped from the stats payload.

### Validate, then execute — always
SQL is parsed with **sqlglot** for the target dialect, regenerated from the AST, and limited to
`SELECT`/set operations on known tables. MongoDB allows only `find`/`aggregate` with stage
allow-lists. **Read-only session flags** and **rollback** back execution on SQL engines.

### MongoDB for app data, not as a fake
Users' business data stays on **their** servers. The app's own users, encrypted connection
passwords, conversations, and workspace objects live in **MongoDB** via `django-mongodb-backend`,
with ObjectId primary keys and Mongo-specific migrations for Django's built-in apps.

### Table selection is a product feature, not a footnote
Sending an entire warehouse schema blows the context window and invites cross-table mistakes.
You explicitly choose what the AI may see; the validator rejects everything else.

### Cross-platform client, one API
**Flutter** targets web and desktop for demos and field use, with a single REST surface and bearer
tokens in **flutter_secure_storage** — no database passwords on the client after save.

### What I deliberately scoped

| Cut | Why |
|---|---|
| **Arbitrary write SQL from chat** | Out of scope; validation enforces read-only paths. Use your DB's native tools for mutations. |
| **Sending full result grids to the LLM** | Non-negotiable for trust; insights are stats-only when enabled. |
| **One-size "semantic layer" DSL** | Schema + descriptions + glossary kept simpler than a full metrics catalog for v1. |

---

## 🔍 Privacy and Security

| Concern | How it is handled |
|---|---|
| Secrets | Environment variables only; Flutter never sees DB passwords or `OPENAI_API_KEY`. |
| Stored credentials | Fernet encryption (`connections/security.py`); API is write-only for passwords. |
| Sessions | Hashed bearer tokens, TTL, per-device sessions, 2FA optional. |
| User isolation | Every query filtered by owner; other users' ids return 404. |
| SQL injection / exfil | sqlglot validation, disallowed functions, no DDL/DML, table allow-list, row cap + timeout. |
| Mongo pipeline safety | Stage allow-list; `$out`, `$merge`, `$where`, etc. rejected. |
| Network | Resolve hosts; block link-local; optional block on private/loopback. |
| Rate limits | 10/min auth, 30/min chat. |
| Logging | No request bodies, credentials, or result payloads in logs. |

Use a **read-only database user** for every connection. Server-side guards are necessary; least
privilege on the engine is the stronger guarantee.

---

## 🛠 Tech Stack

| Layer | Technologies | Why |
|---|---|---|
| **Frontend** | Flutter 3.41, Dart 3.11, fl_chart, google_fonts | One codebase for web, Windows, Android, iOS |
| **API** | Django 6.1, Django REST Framework | Structured controllers, serializers, throttling |
| **App database** | MongoDB + django-mongodb-backend | Document store fits chat + connection metadata |
| **External DBs** | psycopg, PyMySQL, pymssql, pymongo patterns via connectors | Real execution against user engines |
| **Query safety** | sqlglot | Dialect-aware parse and regenerate |
| **AI** | OpenAI Responses API (`store=false`) | Structured JSON output; no stored responses |
| **Reports** | openpyxl, reportlab | Branded Excel/PDF exports |
| **Crypto / ops** | cryptography (Fernet), paramiko (SSH), pyotp (2FA) | Credentials and access hardening |

### Data model (app MongoDB)

Users own connections, conversations, and messages; workspace adds scheduled reports,
executions, alerts, pins, share links, team members, notifications, usage events, and audit
logs. External query results live in message documents (capped by `QUERY_MAX_ROWS`).

---

## 📁 Project Structure

```
data-fluent/
├── backend/
│   ├── api/
│   │   ├── controllers/
│   │   │   ├── auth/           Register, login, 2FA, sessions, password reset
│   │   │   ├── connections/    CRUD, test, schema, file upload, connectors
│   │   │   ├── chatbot/        LLM, validation, insights, Excel/PDF reports
│   │   │   ├── dashboard/      Overview, pinned charts
│   │   │   ├── reports/        Schedules, executions, downloads
│   │   │   ├── alerts/         Threshold jobs from saved queries
│   │   │   ├── sharing/        Public share tokens
│   │   │   ├── team/           Invites and roles
│   │   │   ├── notifications/ In-app notifications
│   │   │   ├── admin_panel/    Operator overview
│   │   │   └── app/            Config, feedback, usage
│   │   ├── authentication.py   Bearer tokens
│   │   └── tests/
│   ├── database/
│   │   ├── models/             User, connections, messages, workspace entities
│   │   ├── serializers/
│   │   └── migrations/
│   ├── mongo_migrations/       Mongo-compatible auth/contenttypes migrations
│   ├── project/                settings.py, urls.py
│   ├── scripts/                seed_demo_mongo.py
│   ├── assets/                 Logo for PDF/Excel branding
│   ├── manage.py
│   ├── requirements.txt
│   └── .env.example
│
├── frontend/
│   ├── lib/
│   │   ├── screens/            Home, chat, connections, reports, settings, auth
│   │   ├── widgets/            Charts, composer, connection cards, nav
│   │   ├── services/           API clients
│   │   ├── state/              Chat controller, workspace, preferences
│   │   └── theme/
│   ├── assets/images/          app_logo.png
│   └── pubspec.yaml
│
└── README.md
```

---

## 🚀 Getting Started

### Prerequisites

| Tool | Version |
|---|---|
| Python | 3.12+ (tested on 3.13) |
| MongoDB | 6.0+ (local or Atlas) |
| Flutter | 3.41 (Dart 3.11) |
| OpenAI API key | Optional but required for chat |

### 1. Backend

```bash
cd backend
python -m venv .venv
.venv\Scripts\activate          # Windows — use source .venv/bin/activate on macOS/Linux
pip install -r requirements.txt
copy .env.example .env          # fill in secrets — see table below
python manage.py migrate
python manage.py runserver 127.0.0.1:8000
```

| Variable | Required | Purpose |
|---|---|---|
| `DJANGO_SECRET_KEY` | yes | Long random string |
| `CREDENTIALS_ENCRYPTION_KEY` | yes | Fernet key — `python -c "from cryptography.fernet import Fernet; print(Fernet.generate_key().decode())"` |
| `MONGODB_URI`, `MONGODB_DB_NAME` | yes | Application database |
| `OPENAI_API_KEY` | for chat | LLM access |
| `ALLOW_PRIVATE_DB_HOSTS` | no | `true` for localhost DBs in dev |
| `LLM_MODEL`, `LLM_EFFORT` | no | Defaults `gpt-5.5`, `medium` |

### 2. Frontend

```bash
cd frontend
flutter pub get
flutter run -d chrome
flutter run -d windows
```

Default API: `http://127.0.0.1:8000/api`. Override with
`--dart-define=API_BASE_URL=http://10.0.2.2:8000/api` on Android emulator.

### 3. MongoDB notes

- Primary keys are MongoDB `_id` (ObjectId); API responses use `_id`.
- Built-in Django `auth`/`contenttypes` migrations are vendored under `mongo_migrations/`.
- Password reset emails print to the console in dev unless SMTP is configured in `.env`.

---

## 📡 API Reference

Base path: `/api/`. Authenticated routes need `Authorization: Bearer <token>`.
Errors: `{"error": "...", "details": {...}}`.

Interactive schema: run the server and open `/api/` (DRF browsable API where enabled).

<details>
<summary><b>Auth</b></summary>

| Method | Endpoint | Description |
|---|---|---|
| `POST` | `/api/auth/register/` | Create account |
| `POST` | `/api/auth/login/` | Session token |
| `POST` | `/api/auth/logout/` | Revoke current token |
| `GET` | `/api/auth/me/` | Current user |
| `POST` | `/api/auth/password-reset/` | Email 6-digit code |
| `POST` | `/api/auth/password-reset/confirm/` | Confirm reset |
| `POST` | `/api/auth/2fa/*` | Setup, enable, verify, recovery codes |
| `GET` | `/api/auth/sessions/` | Active sessions |
| `POST` | `/api/auth/change-password/` | Change password (revokes other sessions) |

</details>

<details>
<summary><b>Connections</b></summary>

| Method | Endpoint | Description |
|---|---|---|
| `GET`, `POST` | `/api/connections/` | List or create |
| `POST` | `/api/connections/test/` | Test unsaved credentials |
| `GET`, `PUT`, `PATCH`, `DELETE` | `/api/connections/<id>/` | CRUD |
| `POST` | `/api/connections/<id>/test/` | Test saved connection |
| `GET` | `/api/connections/<id>/databases/` | Server catalog |
| `GET` | `/api/connections/<id>/schema/` | Metadata for AI + UI |
| `POST` | `/api/connections/upload/` | Import CSV/Excel |

</details>

<details>
<summary><b>Chat</b></summary>

| Method | Endpoint | Description |
|---|---|---|
| `POST` | `/api/chat/messages/` | Ask a question |
| `GET` | `/api/chat/conversations/` | History |
| `GET`, `DELETE` | `/api/chat/conversations/<id>/` | Thread detail or delete |
| `GET` | `/api/chat/messages/<id>/export/` | Excel (default) or `?type=pdf` |
| `POST` | `/api/chat/messages/<id>/feedback/` | 👍 / 👎 |
| `POST` | `/api/chat/messages/<id>/share/` | Create share link |

`reply.status`: `ok` (with `query` + `result`), `clarification`, or `error`.

</details>

<details>
<summary><b>Dashboard, reports, alerts, share</b></summary>

| Area | Prefix | Highlights |
|---|---|---|
| Dashboard | `/api/dashboard/` | Overview stats, pin/unpin chart answers |
| Reports | `/api/reports/` | Schedules, manual run, execution downloads |
| Alerts | `/api/alerts/` | Create from answer, manual check |
| Public share | `/api/share/<token>/` | No auth |
| Team | `/api/team/` | Invites, accept/decline |
| Notifications | `/api/notifications/` | Unread counts, mark read |
| Admin | `/api/admin-panel/` | Users, feedback (operator) |

</details>

---

## 🧪 Tests

```bash
cd backend
python manage.py test api
```

Chat tests mock the LLM and use MongoDB. Optional connector integration against Docker engines:

```bash
docker run -d --name df-pg -e POSTGRES_PASSWORD=Test_pass123 -p 55432:5432 postgres:17
docker run -d --name df-mysql -e MYSQL_ROOT_PASSWORD=Test_pass123 -e MYSQL_DATABASE=shop -p 53306:3306 mysql:8.4
RUN_CONNECTOR_TESTS=1 python manage.py test api
```

Flutter:

```bash
cd frontend
flutter analyze
flutter test
```

---

## ⚠️ Notes

**Recommended next steps**

1. **Row-level security** policies per connection for multi-tenant teams.
2. **Warehouse-native auth** (OAuth to Snowflake/BigQuery) alongside JDBC-style connectors.
3. **Stronger citation** from summary bullets to exact result cells without sending rows to the LLM.
4. **Embeddings** over past questions (not rows) for "questions like this one" discovery.

**On branding.** Place `app_logo.png` in `frontend/assets/images/` and `backend/assets/` for
reports and the app icon (`dart run flutter_launcher_icons` after updating the image).

<div align="center">

---

**Muhammad Umar Tariq** · [GitHub](https://github.com/umartariqdev330/data-fluent)

</div>