# WriTool

Cross-platform paraphrasing and document-rewriting application for students. One Flutter codebase targets Windows desktop and Android; a Python/FastAPI backend owns all configuration, secrets, database access, document processing, and provider integration.

## Current status: Stage 9 — release preparation (blocked on production inputs)

Implemented:
- Git repository and ignore rules
- Flutter shell (adaptive desktop/mobile navigation, light/dark themes, routing, shared design tokens)
- FastAPI skeleton (environment-based settings, structured logging, uniform errors, health endpoint)
- Real paraphrasing through a provider-agnostic backend service with local and OpenAI-compatible adapters
- TXT and DOCX document import, ordered text extraction, style preservation, chunked rewriting, reconstruction, and export
- Clear, safe failure messages; no document contents in logs; PDF exposed as planned only
- Docker Compose definition for PostgreSQL 18
- Writing tools: grammar improvement, short/detailed summaries with main ideas and key points, sentence alternatives, tone-aware vocabulary suggestions, five tone choices, and side-by-side text comparison with change highlights
- Free user accounts with bcrypt password hashing, revocable bearer sessions, and secure client token storage
- Database-backed, user-isolated paraphrase and document history with search, filters, saved results, individual deletion, and clear-all
- Account preferences that sync when signed in, plus account deletion that removes all associated data

Not implemented yet: PDF import/export. There are no paid tiers, subscriptions, or premium-only features.

Release preparation is documented in [docs/installation.md](docs/installation.md), [docs/user-guide.md](docs/user-guide.md), [docs/developer-guide.md](docs/developer-guide.md), [docs/backend-deployment.md](docs/backend-deployment.md), [docs/environment-configuration.md](docs/environment-configuration.md), and [docs/known-limitations.md](docs/known-limitations.md).

A production Windows build is blocked by the missing Visual Studio C++ toolchain. The Android release APK exists but uses a locally generated placeholder signing key and a reserved placeholder API host, so it is not ready for distribution. See [docs/known-limitations.md](docs/known-limitations.md).

## Layout

```
app/      Flutter client (Windows + Android from one codebase)
server/   FastAPI backend, all secrets and integrations
docs/     Setup and architecture notes
```

## Quick start

See [docs/setup.md](docs/setup.md). Architecture rules are in [docs/architecture.md](docs/architecture.md).

## Name

The application name is **WriTool** across all platforms and documentation.
