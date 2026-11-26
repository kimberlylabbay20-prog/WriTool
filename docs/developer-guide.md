# Developer guide

## Layout

- `app/`: Flutter client for Windows and Android.
- `server/`: FastAPI backend, models, migrations, and tests.
- `deploy/`: production container config, proxy config, backup scripts, and packaging scripts.
- `docs/`: setup, architecture, release, and operations documentation.

## Local setup

See [setup.md](setup.md). The backend uses `server/.env`; the client receives only the API base URL through a build-time define.

## Verification commands

```powershell
cd server
.venv\Scripts\python.exe -m pytest -q
.venv\Scripts\python.exe -m pip_audit -r requirements.txt --format json
.venv\Scripts\python.exe -m alembic upgrade head --sql

cd ..\app
flutter analyze
flutter test
```

Current results: 74 backend tests passed, 56 Flutter tests passed, `flutter analyze` clean, and `pip-audit` reported no known vulnerabilities.

## Build commands

Android release (requires a real HTTPS URL supplied outside source control):

```powershell
cd app
flutter build apk --release --dart-define=APP_ENV=production --dart-define=API_BASE_URL=$env:PRODUCTION_API_URL
cd ..
powershell -File deploy\package_android.ps1
```

Windows release:

```powershell
cd app
flutter build windows --release --dart-define=APP_ENV=production --dart-define=API_BASE_URL=$env:PRODUCTION_API_URL
cd ..
powershell -File deploy\package_windows.ps1
```

The Visual Studio "Desktop development with C++" workload is required for the Windows build.

## Android signing

`app/android/app/build.gradle.kts` reads `app/android/key.properties`, which must define:

```text
storeFile=release.keystore
storePassword=...
keyAlias=...
keyPassword=...
```

`app/android/key.properties` and `*.keystore` are ignored by Git. The current keystore is a locally generated placeholder and must be replaced before distribution. Keep the key and passwords in a secure secret store.

## API configuration

`app/lib/core/config/app_config.dart` reads `API_BASE_URL` and `APP_ENV` at build time. Windows debug/profile builds default to `http://127.0.0.1:8000`; Android debug/profile builds default to `http://10.0.2.2:8000`. Release builds require an explicit HTTPS `API_BASE_URL`.

## Backend configuration

Production settings are validated in `server/src/paraphrase_me/core/config.py`. Production requires an explicit `DATABASE_URL`, `POSTGRES_PASSWORD`, and a provider key unless the local transform provider is selected. See [environment-configuration.md](environment-configuration.md).

## Deployment

See [backend-deployment.md](backend-deployment.md). The deployment configuration was validated with `docker compose config`, but containers were not started because the Docker daemon was unavailable.

## Architecture rules

See [architecture.md](architecture.md). The client never holds provider credentials and never calls a provider directly.
