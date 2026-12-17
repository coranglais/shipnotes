# shipnotes

Automated release preparation for Flutter apps: git commits become multi-locale release notes, wrapped in a nine-step pipeline.

**Status:** V1.0.1 (2026-09-10). Validated by end-to-end dry-runs against a real Flutter app; not yet used for a production release. Commit, tag, push and build are exercised by the integration test only. The upload step is stubbed: shipnotes builds the AAB and prints its path, and the upload to Play Console is manual.

## What it does

Built for indie Flutter developers who ship to the Play Store, shipnotes runs a nine-step release pipeline against a Flutter project: preflight checks, version bump, commit collection, LLM-generated release notes in every configured locale, a human review pause, commit and tag, build, upload (stubbed in V1 — see below), and a summary. The LLM step uses the Anthropic API to turn your commit log into user-facing notes across multiple languages. Every step persists its output, so a failed run resumes from the first incomplete step on re-invocation.

## Why

Indie Flutter developers who ship to the Play Store lose hours per release to the same repetitive dance: version bumping, tagging, writing release notes in several languages, uploading an AAB. shipnotes exists to make that dance a single command. It was built first for Cuando, the author's Flutter event-logging app for Android (pre-launch), with a generic extension path planned once V1 has seen real-world use.

## What it doesn't do

shipnotes is Flutter and Play Store-oriented; iOS and App Store Connect aren't supported. It doesn't parse or write `CHANGELOG.md`, doesn't manage ARB files or broader translation workflows beyond release notes, isn't a general CI tool (no PR checks, branch protection, scheduled jobs), and isn't a multi-project orchestrator (one invocation ships one app). The LLM provider is Anthropic only in V1 — other providers (OpenAI, Gemini, local models) are on the V2 roadmap. The upload step is stubbed: the AAB path is printed and the actual upload to Play Console is manual; V2 will integrate the Android Publisher API.

## Prerequisites

- **Dart SDK 3.9.0 or newer** (and below 4.0.0). 3.9.0 is the minimum required by the locked dependencies in `pubspec.lock`, and matches the `environment:` constraint in `pubspec.yaml`. Development and testing are on Dart 3.11. Check with `dart --version`.
- **A Flutter project to run shipnotes against.** It needs a `pubspec.yaml` with a `version: X.Y.Z` (or `X.Y.Z+N`) line, a `main` or `master` release branch, and `git`/`dart`/`flutter` on `PATH`. Preflight invokes all three.
- **An Anthropic API key.** Provision one at <https://console.anthropic.com/settings/keys>. Use a key dedicated to shipnotes (see Credentials below).

## Install

shipnotes is not yet published to pub.dev. V1 runs from a clone via `dart run`:

```sh
git clone https://github.com/coranglais/shipnotes.git
cd shipnotes
dart pub get
```

Invoke against your target project's config:

```sh
dart run bin/shipnotes.dart /path/to/your-flutter-app/shipnotes.yaml
```

The positional argument is the path (absolute or relative) to the target project's `shipnotes.yaml`. shipnotes treats that file's parent directory as the target repo root for every subprocess and file operation. If you omit the argument the CLI defaults to `./shipnotes.yaml` in the current directory.

shipnotes is designed for `dart run` invocation. AOT compilation (`dart compile exe`) is not supported — prompt template assets and the version string aren't bundled into compiled binaries.

## Credentials

shipnotes reads its Anthropic API key from the `SHIPNOTES_ANTHROPIC_KEY` environment variable. Set it before invoking the CLI:

```sh
# Windows (cmd)
set SHIPNOTES_ANTHROPIC_KEY=sk-ant-...

# Windows (PowerShell)
$env:SHIPNOTES_ANTHROPIC_KEY = "sk-ant-..."

# macOS / Linux
export SHIPNOTES_ANTHROPIC_KEY=sk-ant-...
```

Use a key dedicated to shipnotes rather than reusing one master key across multiple tools. Per-tool keys make it easy to rotate, revoke, or audit usage for one tool without disrupting others, and they avoid silent collision with any other tool that reads the conventional `ANTHROPIC_API_KEY` name.

If the variable is missing or empty, preflight and the LLM provider both abort with a multi-line message including the platform-specific syntax above and the provisioning URL.

## Configure your project

shipnotes is driven by a single YAML file in your target project's root: `shipnotes.yaml`. Copy `example/shipnotes.yaml` as a starting point:

```sh
cp /path/to/shipnotes/example/shipnotes.yaml /path/to/your-flutter-app/shipnotes.yaml
```

Fields you must set for your project:

- `app.name`, `app.description`, `app.audience` — passed to the LLM to frame the release notes.
- `output.directory` — where real-run release notes land. The `{version}` placeholder is interpolated at write time. (Dry-run output lives elsewhere; see [Dry-run](#dry-run).)
- `output.locales` — ISO codes you want notes generated in. V1 ships a built-in human-name map covering `en`, `es`, `fr`, `ca`, `ru`, `cs`. Unknown codes are rejected when the config is loaded, before any step runs; the error lists the supported set. To add a locale, extend the map in `lib/src/llm/locale_names.dart`.
- `pipeline.build_command` and `pipeline.build_output` — the Flutter build command for your project, and the path the resulting AAB lands at.

Optional fields with sensible defaults:

- `commit_source.skip_prefixes` — conventional-commit types excluded from release notes. Empty by default; the example excludes `chore`, `refactor`, `test`, `docs`, `ci`, `build`.
- `pipeline.require_clean_git`, `require_main_branch`, `run_dart_analyze`, `run_dart_format_check`, `run_tests`, `run_arb_consistency_check` — each preflight check defaults to `true`. Set to `false` per check to skip.
- `pipeline.arb_directory` + `arb_template` — set both to enable the ARB consistency check. Leaving `arb_directory` unset skips the check entirely; setting it without `arb_template` is an error.
- `llm.model` (default `claude-opus-4-7`), `llm.max_tokens` (default `2000`).

`output.formatter` is `play_store` in V1 — the only formatter shipped. Per-locale character budget (500 chars) is owned by the formatter, not configurable from YAML.

## First run

Run a dry-run first. It calls the Anthropic API (spends tokens) so you can review the real release notes shipnotes would generate, but it mutates nothing the parting message can't tell you how to discard — see [Dry-run](#dry-run) below.

```sh
dart run bin/shipnotes.dart /path/to/your-flutter-app/shipnotes.yaml --dry-run --skip-confirmation
```

`--skip-confirmation` bypasses the human-review pause so the preview runs end-to-end without waiting on stdin. Review the generated notes in `.shipnotes/dry-run/{locale}.txt` against the commits that landed since the last release tag (any tag of the form `vX.Y.Z` or `vX.Y.Z+N`; if none exists, the whole history is used).

Because LLMs are non-deterministic, the real run will generate notes that convey the same content but may differ in wording from the preview. Use the dry-run to confirm the commits are summarized correctly and the tone is right — not to lock in exact phrasing.

When the preview looks good, drop the flags and run for real:

```sh
dart run bin/shipnotes.dart /path/to/your-flutter-app/shipnotes.yaml
```

The pipeline pauses once after generating notes; type `yes` (case-insensitive) to confirm. shipnotes then bumps `pubspec.yaml`, commits the bump together with the release-note files, tags the commit `v{version}` with the build number included (for example `v1.0.1+4`), pushes with `--follow-tags`, and runs the build. Upload is a stub in V1 — the run prints the AAB path and exits with a manual-action notice.

Each locale's release notes must fit the formatter's per-locale character budget (500 characters for Play Store). When the LLM's first response exceeds the limit for any locale, shipnotes retries up to two more times asking only for shortened versions of the offending locales. If retries don't converge, files are written anyway and the human-review pause surfaces a warning naming each locale and its actual/max length. The pause then re-reads each file from disk and enforces the budget before continuing — `--skip-confirmation` does NOT bypass this check; use `--allow-over-limit` to ship over-budget content explicitly.

If a step aborts the pipeline — generate-notes throws, you reject at the human-review pause, the build fails, etc. — shipnotes prints a parting message listing files written but not committed (a bumped `pubspec.yaml`, a `release_notes/v{version}/` directory) and a copy-pasteable cleanup recipe. State files under `.shipnotes/state/` are preserved so re-running shipnotes picks up at the first incomplete step; the recipe is there if you want to discard and start fresh instead.

## Flags

| Flag | Description |
|---|---|
| `--version-bump=patch\|minor\|major` | Which semver component to bump. Defaults to `patch`. |
| `--force` | Clear all persisted pipeline state before running. Every step re-runs from scratch. |
| `--force-step=N` | Clear state from step `N` (1–9) onward. Useful for "redo the generate-notes step but keep everything before it." |
| `--verbose` | Debug-level logging, including captured subprocess output. |
| `--dry-run` | Preview the release without irreversible side effects. Still spends API tokens; writes the preview to `.shipnotes/dry-run/`. See [Dry-run](#dry-run). |
| `--skip-confirmation` | Skip the human-review pause. Intended for CI / automated runs. Does NOT bypass the per-locale length-budget check; combine with `--allow-over-limit` to ship over-budget content from automated runs. |
| `--allow-over-limit` | Allow per-locale release notes that exceed the formatter's character budget even after LLM retries fail to converge. Off by default. |
| `--help`, `-h` | Print usage and exit. |

## Dry-run

`shipnotes --dry-run` previews a release without touching the things a real
ship would touch:

- `pubspec.yaml` is **not** modified. The next version is computed and
  reported, but the file on disk is unchanged.
- The Anthropic API **is** called (it spends tokens). Real release notes are
  produced so the preview reflects what would actually ship.
- Generated notes are written to `.shipnotes/dry-run/{locale}.txt` (cleared at
  the start of each dry-run) instead of `release_notes/v{version}/`.
- No checkpoint state is persisted, so a dry-run never affects a subsequent
  real run's resume cache.
- Wording in the real run will differ from the preview — LLMs are
  non-deterministic. The preview confirms the shape and substance of what
  will ship, not the exact text.
- Skipped: commit, tag, push, build, upload.

Combine with `--skip-confirmation` to preview non-interactively.

## Design

See [DESIGN.md](DESIGN.md) for architecture, non-goals, and the extension-seam design.

## Development

```sh
dart pub get
dart analyze
dart format --output=none --set-exit-if-changed .
dart test
```

All tests run offline: the Anthropic API is mocked, and the integration test drives the full pipeline against a throwaway git repo with a local bare remote. You need `git` and `dart` on `PATH`; Flutter is not required. Formatter output varies between Dart releases, so CI runs the format check on Dart 3.11.5 only; use that version if you want the check to match locally.

## How this was built

shipnotes was designed by its author and implemented by Claude Code. The author wrote the design ([DESIGN.md](DESIGN.md)) and the task-by-task plan ([IMPLEMENTATION_PLAN.md](IMPLEMENTATION_PLAN.md)), signed off on a recon pass before each task, and reviewed the result. Claude Code wrote the code and tests against the plan and kept [PROGRESS.md](PROGRESS.md) as the running log: recon notes, decisions, deviations from the plan, and the audits that preceded each release.
