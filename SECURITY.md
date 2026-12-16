# Security

DataFluent holds credentials for other people's databases and sends schema text to a model provider. The threat model is organized around those two facts.

## Assets

| Asset | Protection in this repository |
|---|---|
| Warehouse passwords and SSH material | Fernet (`CREDENTIALS_ENCRYPTION_KEY`), write-only in the API |
| Uploaded spreadsheets and report files | `encrypt_bytes` / `decrypt_bytes` |
| Session tokens | Stored hashed, with TTL, revocable per device |
| Result rows | Kept in MongoDB for the product. Omitted from model calls |
| `OPENAI_API_KEY`, `DJANGO_SECRET_KEY` | Environment only. The Flutter client never receives them |

## Trust boundaries

1. **Browser or device.** Holds the bearer token in `flutter_secure_storage`. After save, it does not hold the warehouse password.
2. **Django.** Decrypts credentials to open a short-lived connection. Validates a query before execution. Applies owner filters.
3. **Customer engine.** Should be a read-only database user. Server-side checks are the backstop. The engine grant is the stronger control.
4. **OpenAI.** Receives the question, selected schema text, and earlier questions and query strings. `store=false` is set on the Responses API call. Result grids are not part of that payload.

## Query controls

Implemented in `backend/api/controllers/chatbot/query_validator.py` and the connectors.

| Engine | Rule |
|---|---|
| SQL | Parse with sqlglot for the target dialect, regenerate from the AST, allow `SELECT` and set operations, block DDL/DML and a function denylist, require tables to be in `allowed_tables` |
| SQL session | Read-only session flags and rollback after execution |
| MongoDB | `find` / `aggregate` only, stage allow-list, reject `$out`, `$merge`, `$where` |
| Both | Statement timeout and `QUERY_MAX_ROWS` |

Host resolution blocks link-local and metadata addresses. Private and loopback hosts are blocked unless `ALLOW_PRIVATE_DB_HOSTS=true`, which local development needs.

## Account controls

- Optional TOTP and recovery codes.
- Password change revokes other sessions.
- Team roles exist for shared workspaces.
- Admin panel routes are for operator accounts.
- Rate limits: 10/min on auth, 30/min on chat.
- Logs are not supposed to contain request bodies, credentials, or result payloads.

Public share links bypass login on purpose. They expose one stored answer, including its result table. Creating a link is an explicit action on a message.

## Residual risk

| Risk | Why it remains |
|---|---|
| A validated `SELECT` can still read everything the database user can read on allow-listed tables | Row-level policy is not implemented |
| Schema text can contain sensitive names | The model sees column names and descriptions for selected tables |
| Insights mode sends aggregates | It is off by default. Column-name stripping is a heuristic |
| SSH private keys at rest | Protected by the same Fernet key. Loss of `CREDENTIALS_ENCRYPTION_KEY` is loss of every saved secret, and rotation is an operational event |
| Alert and notification routers | Present as modules, not mounted. An accidental include later should repeat the same owner checks |

Use a dedicated read-only user per connection. Do not point the product at a superuser, even though the validator refuses writes.
