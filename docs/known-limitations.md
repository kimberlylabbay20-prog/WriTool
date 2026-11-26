# Known limitations

## Release blockers

- Windows release build: not generated. Flutter could not find the Visual Studio "Desktop development with C++" workload, MSVC v142 tools, CMake tools for Windows, or the Windows 10 SDK.
- Android signing: the generated release keystore is a local placeholder, not an organization-controlled production key.
- Android API URL: the existing release APK contains an obsolete placeholder URL. A real HTTPS endpoint must be supplied at build time.
- Production backend deployment: configuration was validated but not run because the Docker daemon was unavailable.

## Product limitations

- PDF import and export are planned but not implemented.
- The bundled logo and icons are generated from the user-supplied `app/assets/branding/new_logo.jpe`; release APK and Windows installer have not been rebuilt with them.
- No paid tiers, subscriptions, or premium-only features exist.
- The client API URL is compiled into the app; changing it requires a rebuild.
- Windows desktop startup and document import/export were not exercised in a built Windows app.
- Android exports were verified through the backend and app result views; exported files were not located in shared device storage.

## Operational limitations

- No rate limiting or account lockout is implemented for registration, login, or provider-backed endpoints. Add it at the gateway before public exposure.
- Registration reveals whether an email is already registered through its response status.
- Docs and health routes are public unless restricted at the proxy.
- There is no application-level metrics exporter; monitoring relies on logs and health polling.
- Upload streaming is capped inside the endpoint and Nginx caps the body at 12 MB, but the ASGI server still receives the HTTP request before application validation.
- DOCX parsing checks archive entry count and declared uncompressed size, but it does not stream-parse archives.
- Backup and restore scripts were not executed against a live PostgreSQL container.

## Verification not performed

- No Windows installer was produced.
- No Android App Bundle was produced.
- No Play Store submission was made.
- No production DNS, TLS certificate, or HTTPS endpoint was configured.
- No signed production build using an organization key was produced.
