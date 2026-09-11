# Changelog

All notable changes to shipnotes will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.0.1] — 2026-09-10

### Fixed

- The previous-release tag lookup now accepts tags with a build-number suffix (`v1.0.1+4`), matching the `v{version}` shape the commit-and-tag step writes. Before this fix the lookup pattern anchored at the patch number, so a tag written by shipnotes itself was never matched and every release after the first silently generated notes from the repo's entire history instead of failing. The bug was invisible because the integration test performs a single release, so the previous-tag path was never exercised against a tag shipnotes had written; the source tests only seeded bare `vX.Y.Z` tags. Tags keep the build number; the pattern was loosened rather than the tag changed.

## [1.0.0] — 2026-05-31

First public release.

- Nine-step release pipeline: preflight, version bump, collect commits, generate notes, human review, commit and tag, build, upload (stub), summarize.
- LLM-generated release notes in six locales (en, es, fr, ca, ru, cs) via the Anthropic API.
- Per-locale length validation with auto-retry and soft fall-through to the human-review step.
- `--dry-run` mode that computes the next version without writing `pubspec.yaml`, writes preview notes to `.shipnotes/dry-run/`, persists no state, and skips all irreversible actions.
- Resumable pipeline state under `.shipnotes/state/`; a re-run skips checkpoints whose inputs are unchanged.
- Parting messages with copy-pasteable cleanup recipes on failed or aborted runs.
- README covering install, configuration, first run, dry-run behavior, and scope limits.
