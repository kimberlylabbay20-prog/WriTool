# User guide

## Sign in

Open WriTool and register or sign in with an email address and a password of at least eight characters. Your session is stored in platform secure storage and is cleared on sign-out, account deletion, or an expired session.

Paraphrasing remains available without an account. History and account preferences require sign-in.

## Writing workspace

1. Open **Paraphrasing** from the navigation rail or bottom navigation.
2. Choose one of eight styles: Standard, Academic, Simple, Formal, Fluent, Shorter, Expanded, or Creative.
3. Choose a strength: Light, Moderate, or Extensive.
4. Paste or type your text and submit.
5. Review the rewritten text, token usage, and any warning shown by the backend.

## Documents

1. Open **Documents**.
2. Choose **Import files** and select a TXT or DOCX file.
3. Select a style and process the document.
4. Use **Export as TXT** or **Export as DOCX** to save the result.

PDF import and export are planned but not available. Uploaded files are not stored; only document-derived history entries are saved when you are signed in and history saving is enabled.

## Writing tools

The **Writing Tools** section provides grammar review, short and detailed summaries, sentence alternatives, vocabulary suggestions, tone adjustment, and side-by-side comparison with change highlights. Select the tool, enter text, choose any requested options, and review the labelled result.

## History

Open **History** to search your saved results, filter by mode and source, show only saved entries, delete individual entries, or clear all history. History is scoped to your account. Turning off history saving stops new entries but does not remove existing ones.

## Settings

Use **Settings** to change appearance and language locally, and to manage account preferences for history saving and document-derived history. Account deletion removes your sessions, preferences, and history.

## Privacy and storage

- Passwords are never stored on the device.
- Session tokens are stored in platform secure storage.
- Preferences for theme and language stay on the device.
- History text is stored server-side and truncated according to backend configuration.
- Document contents are never logged.

## Known release caveats

The Android artifact in this workspace uses a placeholder signing key and a reserved placeholder API host. The Windows release build was not generated. See [known-limitations.md](known-limitations.md) before distributing either client.
