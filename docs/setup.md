# Setup

## Prerequisites

- Flutter 3.44+ / Dart 3.12+ (already installed)
- Python 3.14+ with pip (already installed)
- Docker Desktop running, for PostgreSQL
- Android SDK platform 36 (the Flutter app targets `compileSdk = 36`)
- `flutter_plugin_android_lifecycle` is pinned to `2.0.22` in `app/pubspec.yaml` so `file_picker 8.3.7` remains AAR-metadata compatible
- Visual Studio "Desktop development with C++" workload, required only for Windows desktop builds (currently missing)

## Backend

```powershell
cd server
python -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
Copy-Item .env.example .env    # then edit the local password/DATABASE_URL
```

From the repository root:

```powershell
docker compose up -d postgres
docker compose ps
```

Compose exposes PostgreSQL on host port **5433** because a native PostgreSQL 18 service already uses 5432 on this machine.

Run the API:

```powershell
cd server
uvicorn paraphrase_me.main:app --app-dir src --reload
```

Apply the account/history schema once PostgreSQL is running:

```powershell
cd server
.venv\Scripts\python.exe -m alembic upgrade head
```

Health check: `http://127.0.0.1:8000/api/v1/health`

Backend verification:

```powershell
cd server
.venv\Scripts\python.exe -m pytest -q
```

Key endpoints:

- `POST /api/v1/auth/register`, `POST /api/v1/auth/login`, `POST /api/v1/auth/logout`
- `GET /api/v1/me`, `DELETE /api/v1/me`
- `GET /api/v1/me/preferences`, `PUT /api/v1/me/preferences`
- `GET /api/v1/history`, `DELETE /api/v1/history`, `PATCH /api/v1/history/{id}`, `DELETE /api/v1/history/{id}`
- `POST /api/v1/paraphrase`
- `GET /api/v1/paraphrase/capabilities`
- `GET /api/v1/usage`
- `GET /api/v1/documents/formats`
- `POST /api/v1/documents/import`
- `POST /api/v1/documents/process`
- `POST /api/v1/documents/export`
- `GET /api/v1/writing-tools/capabilities`
- `POST /api/v1/writing-tools/grammar`
- `POST /api/v1/writing-tools/summarize`
- `POST /api/v1/writing-tools/sentences`
- `POST /api/v1/writing-tools/vocabulary`
- `POST /api/v1/writing-tools/tone`
- `POST /api/v1/writing-tools/compare`

## Flutter client

```powershell
cd app
flutter pub get
flutter analyze
flutter test
flutter run -d windows
flutter emulators --launch Pixel_5
flutter run
```

The client stores session tokens in platform secure storage (`flutter_secure_storage`). Sign in from the first screen; paraphrasing without an account remains available, but history and account preferences require sign-in.

Windows uses `http://127.0.0.1:8000` by default. Android debug/profile builds use `http://10.0.2.2:8000` automatically. For a physical Android device, pass the Windows host LAN address explicitly:

```powershell
flutter run --dart-define=API_BASE_URL=http://192.168.1.239:8000
```

For either Android target, start the backend with `--host 0.0.0.0 --port 8000` and allow TCP 8000 through Windows Firewall.

Android debug build verification:

```powershell
flutter build apk --debug
flutter build apk --debug --dart-define=API_BASE_URL=http://192.168.1.239:8000
```

### Login timeout troubleshooting

`The server did not respond in time` means the client reached no usable HTTP response. Check these causes in order:

- The installed release APK may still contain the obsolete `https://api.paraphraseme.invalid` placeholder. It cannot reach a server; rebuild with a real `--dart-define=API_BASE_URL=<https-url>` when a production backend exists.
- The Android emulator must use `http://10.0.2.2:8000` when the backend runs on the Windows host. Desktop uses `http://127.0.0.1:8000`.
- The backend must be started with `--host 0.0.0.0 --port 8000`, and Windows Firewall must allow inbound TCP 8000. The firewall rule requires administrator rights.
- Health must pass first: `http://127.0.0.1:8000/api/v1/health`. A healthy response with failing registration or login points to database configuration, not the client network path.
- Docker Compose exposes PostgreSQL on host port `5433`. If `docker compose ps` shows no database, start it before testing registration or login.

## Verification checklist

- `git status` shows no ignored secret files
- `flutter analyze` clean
- `flutter test` passing
- `pytest` in `server/` passing
- Android `flutter build apk --debug` succeeding
- API health endpoint returns the application name
- `server/.env` is not committed and no provider key appears in source

## Release documentation

For production builds, deployment, and known blockers, see:

- [installation.md](installation.md)
- [user-guide.md](user-guide.md)
- [developer-guide.md](developer-guide.md)
- [backend-deployment.md](backend-deployment.md)
- [environment-configuration.md](environment-configuration.md)
- [known-limitations.md](known-limitations.md)
