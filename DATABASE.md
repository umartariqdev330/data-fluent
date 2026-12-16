# Database

The application database is MongoDB (`MONGODB_URI`, `MONGODB_DB_NAME`). Primary keys are ObjectIds and the API returns them as `_id`.

Customer warehouses are not copied into this database. A message may store the capped result of one executed query (`QUERY_MAX_ROWS`) so the product can chart it, export it, and reopen it.

Models are registered from `backend/database/models/__init__.py`.

## Identity

| Model | Role |
|---|---|
| `User` | Account |
| `AuthToken` | Hashed bearer token, expiry, device session |
| `PasswordResetCode` | Short-lived reset code |
| `LoginChallenge` | 2FA challenge |
| `TeamMember` | Invite and `TeamRole` |

## Connections

`DatabaseConnection` (`db_connection.py`)

| Field group | Contents |
|---|---|
| Identity | `user`, `name`, `db_type` |
| Target | `host`, `port`, `database_name`, `username` |
| Secrets | `encrypted_password`, `encrypted_ssh_password`, `encrypted_ssh_key` |
| File import | `stored_file`, `original_file_name` |
| Planner scope | `allowed_tables`, `table_descriptions`, `column_descriptions` |

`ImportedSchema` holds the parsed file schema. `GlossaryTerm` stores vocabulary the planner should prefer. Ciphertext is produced by `encrypt_secret` / `encrypt_bytes` in `api/controllers/connections/security.py`. The API does not echo passwords back.

## Conversation

| Model | Role |
|---|---|
| `Conversation` | A thread on one connection |
| `Message` | Role, status, the executed query, and the capped result |
| `Feedback` | Rating on a message |
| `SavedQuery` | A query worth running again |
| `PinnedChart` | A chart pinned to Home |
| `ShareLink` | Unguessable token for one answer |

`MessageRole` and `MessageStatus` are the enums on `Message`.

## Workspace

| Model | Role |
|---|---|
| `ScheduledReport` | Cron-style rerun. Format and frequency enums sit beside it |
| `ReportExecution` | One run, status, encrypted output file |
| `Alert` | Numeric threshold on a saved query, operator and frequency enums |
| `Notification` | In-app notice |
| `UsageEvent` | Metering |
| `AuditLog` | Operator-relevant actions |

Report files and uploaded workbooks are encrypted at rest (`api/encrypted_files.py`).

## Relationships

```text
User 1 ── * DatabaseConnection 1 ── * Conversation 1 ── * Message
User 1 ── * ScheduledReport 1 ── * ReportExecution
User 1 ── * Alert
User 1 ── * TeamMember
Message 1 ── 0..1 ShareLink
Message 1 ── 0..1 PinnedChart
```

External engines (MySQL, PostgreSQL, SQL Server, MongoDB) are referenced by a connection row. Their tables are not mirrored. Schema snapshots on the connection are metadata for the prompt and the allow-list.

Django's own `auth` and `contenttypes` migrations are the Mongo-compatible copies under `backend/mongo_migrations/`.
