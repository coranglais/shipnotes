# shipnotes

Automated release preparation for Flutter apps: git commits become multi-locale release notes, wrapped in a nine-step pipeline.

**Status:** V1 in development — not yet published.

## What it does

shipnotes runs a nine-step release pipeline against a Flutter project: preflight checks, version bump, commit collection, LLM-generated release notes in every configured locale, a human review pause, commit and tag, build, upload, and a summary. The LLM step uses the Anthropic API to turn your commit log into user-facing notes across multiple languages. Every step persists its output, so a failed run resumes from the first incomplete step on re-invocation.

## Why

Indie Flutter developers who ship to the Play Store lose hours per release to the same repetitive dance: version bumping, tagging, writing release notes in several languages, uploading an AAB. shipnotes exists to make that dance a single command. It was built for the Cuando app first, with a generic extension path planned once V1 has seen real-world use.

## Design

See [DESIGN.md](DESIGN.md) for architecture, non-goals, and the extension-seam design.
