# Environment configuration

## Backend variables

The backend reads variables from the process environment or `server/.env`. Production uses `deploy/.env.production`.

| Variable | Default | Purpose |
| --- | --- | --- |
| `APP_NAME` | `WriTool` | Application name in logs and health response. |
| `ENVIRONMENT` | `development` | Set to `production` to enable strict validation. |
| `LOG_LEVEL` | `INFO` | One of `CRITICAL`, `ERROR`, `WARNING`, `INFO`, `DEBUG`, `NOTSET`. |
| `API_PREFIX` | `/api/v1` | Router prefix. |
| `POSTGRES_DB` | `paraphrase_me` | Database name for the Compose service. |
| `POSTGRES_USER` | `paraphrase_me` | Database user for the Compose service. |
| `POSTGRES_PASSWORD` | empty | Required in production. |
| `DATABASE_URL` | local Compose URL | SQLAlchemy URL. Required in production. |
| `PARAPHRASE_PROVIDER` | empty | Provider name; empty or `none` selects `local_transform`. |
| `PARAPHRASE_API_KEY` | empty | Required in production for remote providers. |
| `PARAPHRASE_MODEL` | empty | Provider model name. |
| `PARAPHRASE_BASE_URL` | `https://api.openai.com/v1` | Compatible provider base URL. |
| `PROVIDER_TIMEOUT_SECONDS` | `20` | Per-request provider timeout. |
| `PROVIDER_MAX_RETRIES` | `2` | Provider retry count. |
| `PROVIDER_RETRY_DELAY_SECONDS` | `0.5` | Delay between retries. |
| `MAX_INPUT_CHARS` | `8000` | Maximum request text size. |
| `MAX_OUTPUT_TOKENS` | `1200` | Maximum generated tokens. |
| `DOCUMENT_MAX_BYTES` | `10485760` | Upload size limit. |
| `DOCUMENT_CHUNK_TARGET_CHARS` | `2500` | Target document chunk size. |
| `DOCUMENT_CHUNK_MAX_CHARS` | `4000` | Maximum document chunk size. |
| `SESSION_TTL_MINUTES` | `43200` | Session lifetime, 30 days. |
| `HISTORY_TEXT_LIMIT` | `8000` | Maximum stored characters per text field. |
| `ACCOUNT_TOKEN_TTL_MINUTES` | `10` | Email verification and password reset link lifetime. |
| `LOGIN_RATE_LIMIT_PER_MINUTE` | `10` | Login attempt limit. |
| `ACCOUNT_EMAIL_RATE_LIMIT_PER_MINUTE` | `10` | Verification and verification request limit. |
| `PASSWORD_RESET_RATE_LIMIT_PER_MINUTE` | `10` | Password reset request and submission limit. |
| `PUBLIC_API_RATE_LIMIT_PER_MINUTE` | `240` | Guest-accessible paraphrasing, document, and Writing Tools request limit. |
| `EMAIL_BACKEND` | `file` | `file` writes local `.eml` files; `smtp` delivers through SMTP. Guest mode does not require email. |
| `EMAIL_FILE_DIR` | `.email-outbox` | Directory for development `.eml` messages. |
| `CONFIRMATION_BASE_URL` | `http://127.0.0.1:8000` | Public backend base URL used in verification and reset links. Must be HTTPS in production. |
| `SMTP_HOST` | empty | SMTP server host, for example the planned Brevo SMTP host. Required in production. |
| `SMTP_PORT` | `587` | SMTP server port. |
| `SMTP_FROM_EMAIL` | `noreply@writool.local` | From address for account security email. Required in production. |
| `SMTP_USERNAME`, `SMTP_PASSWORD` | empty | Optional SMTP authentication credentials. |
| `SMTP_USE_TLS`, `SMTP_USE_SSL` | `true`, `false` | SMTP transport security flags. |
| `SMTP_TIMEOUT_SECONDS` | `10` | SMTP connection timeout. |
| `AI_PROVIDER`, `AI_API_KEY`, `AI_MODEL` | empty | Legacy aliases retained for compatibility. |

Production startup fails when:

- `ENVIRONMENT=production` and `DATABASE_URL` is missing or still the local development URL.
- `POSTGRES_PASSWORD` is empty.
- A remote provider is selected without `PARAPHRASE_API_KEY`.
- Any positive-size limit is less than one.
- `EMAIL_BACKEND` is not `file` or `smtp`.
- `EMAIL_BACKEND=smtp` without `SMTP_HOST` and `SMTP_FROM_EMAIL`.
- `ENVIRONMENT=production`, `EMAIL_BACKEND=smtp`, and a non-HTTPS `CONFIRMATION_BASE_URL`.
- `LOG_LEVEL` is not recognized.

Guest access does not require email or SMTP. For local development without an SMTP provider, keep `EMAIL_BACKEND=file` and inspect `.eml` files under `EMAIL_FILE_DIR`. For a real SMTP test, set `EMAIL_BACKEND=smtp`, `SMTP_HOST`, `SMTP_PORT`, `SMTP_FROM_EMAIL`, and `CONFIRMATION_BASE_URL` in `server/.env`; leave credentials empty only for an unauthenticated local relay. Brevo remains the planned provider and must be supplied through environment configuration, never source control.

## Client variables

`API_BASE_URL` and `APP_ENV` are Dart environment constants, not runtime settings.

| Variable | Purpose |
| --- | --- |
| `APP_ENV` | `development` (Windows local), `android-emulator`, `android-device`, or `production`. Defaults from the build mode and host platform. |
| `API_BASE_URL` | Explicit base URL. Required for `android-device` and `production`. Must use HTTPS in production. |

Defaults:

- Windows debug/profile: `http://127.0.0.1:8000`
- Android debug/profile: `http://10.0.2.2:8000`
- Release: no default; the build fails to configure itself until a real URL is supplied.

Development commands:

```powershell
cd app
flutter run -d windows
flutter run --dart-define=APP_ENV=android-emulator
flutter run --dart-define=API_BASE_URL=http://192.168.1.239:8000
```

Use the LAN IPv4 address of the Windows host in the last command when testing on a physical Android device. Start the backend with `--host 0.0.0.0 --port 8000` and allow TCP 8000 through Windows Firewall for device testing.

Production builds require a real HTTPS endpoint supplied outside source control:

```powershell
$productionApiUrl = $env:PRODUCTION_API_URL
flutter build apk --release --dart-define=APP_ENV=production --dart-define=API_BASE_URL=$productionApiUrl
flutter build windows --release --dart-define=APP_ENV=production --dart-define=API_BASE_URL=$productionApiUrl
```

## Files that must never be committed

- `server/.env`
- `deploy/.env.production`
- `app/android/key.properties`
- `*.keystore`
- `*.pem`
- `deploy/certs/`, `deploy/logs/`, `deploy/backups/`
- `artifacts/`
