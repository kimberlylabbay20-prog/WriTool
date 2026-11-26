# Architecture

## Boundaries

- `app/` (Dart): presentation only. It never stores API keys or talks to a provider directly.
- `server/` (Python): owns configuration, secrets, database, document parsing, and all provider calls.
- The client calls the backend over HTTP; the backend calls the configured provider.

## Backend layers

- `core`: settings, logging, shared errors.
- `api/v1`: HTTP routers, request/response models, dependency wiring.
- `domain`: framework-independent contracts for paraphrasing, documents, writing tools, and accounts.
- `application`: use cases that orchestrate domain contracts.
- `infrastructure`: concrete adapters (database, providers, document parsers/exporters).

Dependencies point inward: `api` -> `application` -> `domain` <- `infrastructure`.

## Implemented modules

- Dashboard and navigation shell.
- Paraphrasing Workspace: eight modes, three strengths, real backend results, token usage.
- Document Center: TXT/DOCX import, preview, chunked processing, TXT/DOCX export.
- Accounts: registration, login, logout, session resolution, and account deletion. Passwords are hashed with bcrypt after SHA-256 pre-hashing; session tokens are random 256-bit values stored only as SHA-256 hashes. Sessions expire and are revoked on logout or account deletion.
- History: server-side, user-scoped paraphrase and document results with text search, mode/source/saved filters, pagination, individual deletion, and clear-all. Every query is constrained by the authenticated user id.
- Settings: theme and language stay on the device; history retention preferences sync to the account when signed in.
- Writing Tools: grammar review, summarization, sentence alternatives, vocabulary suggestions, tone adjustment, and text comparison, all routed through the configured writing provider.
- Health endpoint and capability/format discovery endpoints.

## Paraphrasing modes

Standard, Academic, Simple, Formal, Fluent, Shorter, Expanded, Creative.

Strengths: Light, Moderate, Extensive.

## Writing tools

The writing tools reuse the configured provider through `ProviderRequest.task = "writing_tool"`. Tool-specific prompts request labelled blocks, which are parsed and checked before being returned. The offline provider produces the same labelled format so every tool works without external credentials. Comparison is computed locally with a word-level diff; punctuation-only edits are not counted as meaningful changes.

Tool endpoints live under `/api/v1/writing-tools/`: `capabilities`, `grammar`, `summarize`, `sentences`, `vocabulary`, `tone`, and `compare`. Input length, control characters, selected sentences, output structure, and new facts are validated on the backend; the client repeats length and empty-input checks and surfaces loading, empty, error, and success states.

## Document pipeline

1. Detect format from filename/content (`txt` or `docx`; `pdf` is reported as planned).
2. Extract ordered blocks, preserving headings, styles, inline formatting, and flattened table text.
3. Split text into sentence-safe chunks with surrounding context.
4. Rewrite each chunk through the same paraphrasing service used by the workspace.
5. Reconstruct the original format; chunks that fail remain unchanged and are reported.

Uploaded bytes are processed in memory; no custom temporary files are retained. Document contents are never logged.

## Accounts, sessions, and retention

- `POST /auth/register` and `POST /auth/login` return an opaque bearer token. Protected endpoints require `Authorization: Bearer <token>`; invalid, revoked, or expired tokens return `401`.
- Session lifetime is controlled by `SESSION_TTL_MINUTES` and is revocable immediately. The Flutter client stores the token in platform secure storage and clears it on logout, account deletion, or any `401` response.
- Paraphrasing and document processing remain available without an account. Signed-in requests record only the source text, rewritten text, mode, strength, source type, and timestamp, truncated to `HISTORY_TEXT_LIMIT` characters per text field. Uploaded document files are never stored.
- History entries remain in the account until the user deletes them, clears history, or deletes the account. Turning off `save_history` stops new entries; turning off `keep_documents` stops new document-derived entries. Existing entries are not removed by preference changes.
- Preferences for privacy (`save_history`, `keep_documents`) are account-scoped when signed in and fall back to local device values when signed out. Theme and language are always local.
- Account deletion cascades to sessions, preferences, and history. All feature access is free: there are no subscriptions, paid upgrades, or premium-only limits.

## Rules

- Secrets live in `server/.env` (never committed); `.env.example` contains no real values.
- Configuration comes from environment variables.
- No feature is considered complete until it has error handling, logging, and tests.
- The bundled logo and application icon are generated from the user-supplied `app/assets/branding/new_logo.jpe`; the original artwork is preserved unchanged.
