# Installation

## Android

Requirements:

- Android 7.0 (API 24) or newer.
- Network access to the configured backend URL.
- `android.permission.INTERNET` only; document import uses the system file picker, so no storage permission is requested.

Release artifact from this workspace:

- `artifacts/android/paraphrase-me-release.apk`
- SHA-256: `51EDF10FDC99A8EC5B8FC4C55C762E31EC4D8C222277865F43860FDC2E93BEF3`
- Package: `com.paraphraseme.paraphrase_me`
- Version: `1.0.0` (`versionCode 1`)
- Min SDK: 24
- Target SDK: 36

Install with:

```powershell
adb install artifacts\android\paraphrase-me-release.apk
```

This APK was signed with a locally generated placeholder key and an obsolete placeholder server URL. Do not distribute it. Rebuild with an explicit production HTTPS URL and an organization-controlled signing key.

## Windows desktop

A production Windows build could not be generated in this workspace because the Flutter toolchain could not find the Visual Studio "Desktop development with C++" workload. `flutter doctor` identifies the missing MSVC v142 tools, CMake tools for Windows, and Windows 10 SDK.

After installing those components, build and package with:

```powershell
cd app
flutter build windows --release --dart-define=APP_ENV=production --dart-define=API_BASE_URL=$env:PRODUCTION_API_URL
cd ..
powershell -File deploy\package_windows.ps1
```

Expected outputs:

- `app/build/windows/x64/runner/Release/`
- `artifacts/windows/paraphrase-me-windows-x64/`
- `artifacts/windows/paraphrase-me-windows-x64.zip`
- `artifacts/windows/paraphrase-me-windows-x64.zip.sha256`

The Windows bundle includes the Flutter runtime DLLs produced in the release folder. Install the current Microsoft Visual C++ Redistributable on target machines if it is not already present.

The Windows executable uses the API URL compiled into it. Set `PRODUCTION_API_URL` to a real HTTPS endpoint outside source control before building. A release build without that value is not configured and cannot reach a server.

## Backend

The backend is deployed separately. See [backend-deployment.md](backend-deployment.md) and [environment-configuration.md](environment-configuration.md).

## Release verification performed here

- Backend: 74 tests passed; `pip-audit` reported no known vulnerabilities.
- Flutter: `flutter analyze` clean; 56 tests passed.
- Android release APK: installed on Android 14 emulator, launched successfully, and drawn at 360x640, 1080x1920, and 1280x800 with no fatal exceptions.
- Android smoke run against a local API: registration returned 201; preferences, history, import, and both export calls returned 200.
- Windows desktop build and production backend deployment were not verified because of the toolchain and Docker daemon blockers noted above.
