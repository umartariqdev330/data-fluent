# API

Base path: `/api/`. Authenticated routes expect `Authorization: Bearer <token>`.

Error shape:

```json
{ "error": "…", "details": {} }
```

With the server running, the browsable API is available at `/api/` where DRF enables it.

## Auth — `/api/auth/`

| Method | Path | Purpose |
|---|---|---|
| `POST` | `/api/auth/register/` | Create an account |
| `POST` | `/api/auth/login/` | Issue a session token |
| `POST` | `/api/auth/logout/` | Revoke the current token |
| `GET` | `/api/auth/me/` | Current user |
| `POST` | `/api/auth/password-reset/` | Send a 6-digit code |
| `POST` | `/api/auth/password-reset/confirm/` | Complete the reset |
| `POST` | `/api/auth/2fa/*` | Setup, enable, verify, recovery codes |
| `GET` | `/api/auth/sessions/` | List sessions |
| `POST` | `/api/auth/change-password/` | Change password and revoke other sessions |

Auth routes are throttled to 10 requests per minute. Chat is throttled to 30 per minute.

## Connections — `/api/connections/`

| Method | Path | Purpose |
|---|---|---|
| `GET`, `POST` | `/api/connections/` | List or create |
| `POST` | `/api/connections/test/` | Test credentials that are not saved yet |
| `GET`, `PUT`, `PATCH`, `DELETE` | `/api/connections/{id}/` | Read or update. Password fields are write-only |
| `POST` | `/api/connections/{id}/test/` | Re-test a saved connection |
| `GET` | `/api/connections/{id}/databases/` | Catalog on that server |
| `GET` | `/api/connections/{id}/schema/` | Tables, types, and foreign keys used by the UI and the planner |
| `POST` | `/api/connections/upload/` | Import a CSV or Excel file into an encrypted schema |

`db_type` covers MySQL, PostgreSQL, SQL Server, MongoDB, and the file import. SSH tunnel fields are accepted on server connections. Host checks reject metadata addresses and, unless `ALLOW_PRIVATE_DB_HOSTS=true`, private and loopback ranges.

## Chat — `/api/chat/`

| Method | Path | Purpose |
|---|---|---|
| `POST` | `/api/chat/messages/` | Ask a question |
| `GET` | `/api/chat/conversations/` | History |
| `GET`, `DELETE` | `/api/chat/conversations/{id}/` | Thread, or delete it |
| `GET` | `/api/chat/messages/{id}/export/` | Excel, or `?type=pdf` |
| `POST` | `/api/chat/messages/{id}/feedback/` | Positive or negative feedback |
| `POST` | `/api/chat/messages/{id}/share/` | Create a share link for that answer |

`reply.status` is `ok` (includes `query` and `result`), `clarification`, or `error`. An `ok` answer can include up to three charts chosen from the result shape. Without `OPENAI_API_KEY`, chat explains that the model is not configured.

## Workspace

| Area | Prefix | Notes |
|---|---|---|
| Dashboard | `/api/dashboard/` | Overview and pin or unpin a chart |
| Reports | `/api/reports/` | Schedules, manual run, downloads |
| Public share | `/api/share/{token}/` | No authentication. One answer |
| Team | `/api/team/` | Invites, accept, decline |
| Admin | `/api/admin-panel/` | Operator view of users and feedback |

Alert and notification URL modules exist under `backend/api/controllers/alerts/` and `notifications/` and are not included from `backend/api/urls.py`. Clients should not call those prefixes until they are mounted.

## Isolation

Connection, conversation, and message lookups are filtered by the owner. An id that belongs to someone else is a 404, so existence is not confirmed.
