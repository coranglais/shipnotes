# shipnotes — Design

This document captures the architectural decisions for shipnotes. It is the stable reference — it changes rarely. For implementation tasks, see `IMPLEMENTATION_PLAN.md`. For current status, see `PROGRESS.md`.

## What shipnotes is

A Dart CLI tool that automates app release preparation. It turns git commits into multi-locale release notes via the Anthropic API, then drives a release pipeline with configurable preflight checks, version bumping, commit/tag, build, upload (stub in V1), and summary.

Target users: indie developers publishing Flutter apps who want a repeatable, trustworthy release process.

The tool is designed to be useful for Cuando first, generic-ready second. The author's expectation is that V1 is used against one or two of the author's own apps, and V2 (potentially published to pub.dev) happens after real-world use reveals what's missing.

## Non-goals

Worth stating explicitly so future contributors don't expand scope accidentally:

- Not a changelog parser. shipnotes treats the git log as source of truth and does not read or write CHANGELOG.md files for the target app.
- Not a translation platform. The LLM produces release notes in configured locales, but shipnotes does not manage ARB files, POs, or any translation workflow beyond release notes.
- Not a general-purpose CI tool. It's a release tool. CI concerns (PR checks, branch protection, automated test runs) are out of scope.
- Not a multi-project orchestrator. One invocation ships one app.
- Not a background service. CLI only, one-shot execution.

## Architectural principles

**Generic-ready, not generic.** V1 implements concrete classes for Cuando's situation (Flutter, pubspec, Play Store, git) behind interfaces that make adding alternatives an additive change rather than a refactor. No speculative abstractions beyond the interfaces listed below.

**File-driven configuration.** All target-app-specific settings live in `shipnotes.yaml` in the target repo. CLI flags only for things that vary per-run (version bump type, force, force-step, verbose, dry-run, skip-confirmation, allow-over-limit).

**Deterministic where possible, LLM where necessary.** The LLM is used exclusively for generating release notes text. Every other step is deterministic scripting. This keeps the tool predictable and makes failures easy to diagnose.

**Resumable by default.** Each pipeline step persists its output. Re-running after a failure picks up from the first incomplete step. Explicit `--force` re-runs from scratch.

**Secret-safe.** `SHIPNOTES_ANTHROPIC_KEY` is read from environment only. Never logged, never written to disk, never committed. The logger exposes a `redact()` helper that replaces values for keys matching `/key|secret|token|password/i` with `***`; callers opt into redaction when logging structured data (there is no automatic logger-wide filter). The variable is tool-scoped (not the generic `ANTHROPIC_API_KEY`) so users can provision a dedicated, rotatable key per tool.

**Human-in-the-loop at the right moment.** The pipeline pauses exactly once — after release notes are generated, before anything is committed or built. The human reviews, optionally edits the note files, then confirms. Every other step is either a deterministic check (no human input needed) or a mechanical action (trusted because the preceding review confirmed intent).

## Extension seams

Four interfaces represent the realistic extension points. V1 ships one concrete implementation per interface.

- `LLMProvider` — V1 implementation: `AnthropicProvider`. Future: OpenAI, Gemini, local models.
- `CommitSource` — V1 implementation: `GitCommitSource`. Future: GitHub API, Jira, conventional-commits parsers.
- `VersionSource` — V1 implementation: `PubspecVersionSource`. Future: `package.json`, `Cargo.toml`, standalone version files.
- `OutputFormatter` — V1 implementation: `PlayStoreFormatter`. Future: App Store Connect, GitHub Releases, keepachangelog.

  Length constraints are a formatter responsibility, not a global config. Different destinations have radically different limits — Play Store 500 chars per locale, App Store Connect 4000, GitHub Releases effectively unlimited, custom destinations whatever. The `OutputFormatter` interface owns the per-locale length contract; the LLM is told the limit by the formatter, not by global config. This makes adding new formatters (App Store, GitHub Releases, custom destinations) an additive change rather than requiring config-schema rework.

No plugin system, no DI framework. A simple registry in `config.dart` that maps config strings (e.g. `"play_store"`) to factory functions is sufficient for V1.

## The release pipeline

Nine steps. Steps 1–7 are fully implemented in V1. Step 8 is stubbed (prints a manual-step message with a link to the Android Publisher API docs). Step 9 always runs.

1. **Preflight** — git clean, on main, up to date, `dart analyze` clean, `dart format --set-exit-if-changed` clean, `flutter test` (or `dart test` if the target's `pubspec.yaml` lacks a `flutter:` key) passes, ARB consistency check passes (skipped silently if `arb_directory` is unset), required env vars present.
2. **Version bump (compute only)** — read current from pubspec.yaml, compute the next version per the CLI flag, expose in step outputs. **Does not write pubspec.yaml** — the write is deferred to step 6 so that a dry-run, an aborted human review, or a mid-pipeline failure never leaves the version file mutated-but-uncommitted on disk.
3. **Collect commits** — `git log` from the last release tag (or all commits if no tags) to HEAD, filtered by `skip_prefixes` from config. The lookup lists tags sorted by `-version:refname` and takes the first one matching `^v\d+\.\d+\.\d+(\+\d+)?$`, so it accepts both the `v{version}` shape step 6 writes (build number included) and a bare `vX.Y.Z` tag created by hand.
4. **Generate notes** — call LLM with the commit list and config context, receive JSON keyed by locale, write one file per locale to `release_notes/v{version}/{locale}.txt`. If any locale exceeds the formatter's per-locale character budget, retry up to two more times asking only for shortened versions of the over-limit locales (the inline retry prompt names each offender and its actual/max count). If retries don't converge, files are written anyway in soft mode and the over-limit list is recorded in step outputs for step 5 to surface. Under `--dry-run`, notes are redirected to `.shipnotes/dry-run/{locale}.txt` (self-cleaning) so the real ship destination is never touched by a preview.
5. **Human review** — pause; if `$EDITOR` is set, offer to open the primary locale's file in it; wait for yes/no confirmation on stdin. Any over-limit locales from step 4 surface as a warning before the confirmation prompt. After confirmation (or always, under `--skip-confirmation`), re-read each file from disk and enforce the formatter's per-locale character budget — abort unless `--allow-over-limit` is set. Edits to the note files are picked up on confirmation.
6. **Commit and tag** — write the bumped version into pubspec.yaml (the late write paired with step 2's compute-only behavior), single commit `Release v{version}` including pubspec.yaml change and release note files, annotated tag `v{version}` (with message `Release v{version}`), push with `--follow-tags`. `{version}` is the full pubspec version string, build number included — for `1.0.1+4` the tag is `v1.0.1+4` — so the tag records the exact `versionCode` that went to Play. Step 3's lookup pattern must keep accepting that shape; the two were once out of sync (see CHANGELOG 1.0.1). The pubspec write is the only point at which the version file is mutated during the pipeline.
7. **Build** — `flutter build appbundle --release` (command is configurable).
8. **Upload** *(stubbed in V1)* — V2 will call the Android Publisher API. V1 prints what would happen and a link to where the AAB lives.
9. **Summarize** — print what happened, paths to the AAB and release notes, any follow-up actions needed.

## State and resumability

Each step writes its output to `.shipnotes/state/{NN}_{step_name}.json` in the target repo. The file contains inputs (for detecting config changes between runs), outputs, timestamp, and a success flag. On re-run, a step checks whether its state file exists and matches current inputs — if so, it skips with a log message; if not, it runs fresh.

`--force` deletes all state files before running. `--force-step N` deletes from step N onward.

The `.shipnotes/` directory is added to the target repo's `.gitignore` by the preflight step if not already present (with the user's permission — preflight asks once per repo). Under `--dry-run` the prompt is suppressed and the would-prompt is surfaced as an info-level message: dry-runs never mutate user files.

Under `--dry-run` no state is persisted and the real-run resume cache is not consulted. A dry-run is a stateless preview that runs from the top each invocation. The architectural choice keeps two failure modes out of the design: a dry-run can never poison a subsequent real run's cache, and a real run can never silently inherit cached outputs from a prior preview.

When the pipeline aborts mid-run, `bin/shipnotes.dart` inspects `.shipnotes/state/` and emits a structured parting message: a list of files written but not committed (derived from state-file outputs — pubspec from `02_version_bump.json`, release-notes from `04_generate_notes.json`), the resume invocation (re-run shipnotes), and a copy-pasteable cleanup recipe. The recipe targets only the current version's artifacts — it derives `release_notes/v{new_version}/` from the first written file's parent rather than from config, so a stale `release_notes/v{old_version}/` from a prior real ship is never matched. Dry-runs write no state and therefore emit no parting message; the dry-run startup notice already names the preview directory.

## Observability

**Per-step timing markers.** The pipeline emits `==> step_name` when a step starts and `<== step_name (Xs)` when it completes (wall-clock seconds, one decimal). Skipped steps (state-cache hit) get `<== step_name skipped` with no duration. Interactive steps — those whose `isInteractive` getter returns true, currently only `HumanReviewStep` — get `<== step_name` with no duration, because wall-clock on a human pause measures how long someone took to make tea, which is noise, not signal.

**Live subprocess output.** Two long-running subprocesses stream their stdout and stderr to the parent in real time: `flutter test` (or `dart test`) in preflight, and the configured build command. Live output keeps the user from mistaking a slow step for a hang. Every other subprocess is silent-capture; `--verbose` causes captured stdout to also be logged at debug level so a user can inspect what fast subprocesses produced.

## Prompt architecture

LLM prompts live as plain text files in `lib/src/llm/prompts/`, not as hardcoded strings. Placeholders use `{{variable}}` syntax. Rationale:

- Prompts are reviewable in PRs as text, not buried in Dart string literals.
- Contributors (or the user) can iterate on prompts without recompiling.
- Prompts can be version-controlled and diffed meaningfully.

The single V1 prompt is `release_notes.prompt`. Variables are interpolated by the prompt template loader. **Locales are passed in via config — never hardcoded in the prompt template.**

## Configuration

Single YAML file in the target repo root: `shipnotes.yaml`. A complete example lives at `example/shipnotes.yaml` in this repo and is used as a smoke test by the config loader test suite.

Top-level sections: `app`, `version_source`, `commit_source`, `output`, `llm`, `pipeline`.

Defaults are applied at load time and documented in doc comments on the `ShipnotesConfig` class fields. Unknown keys at any nesting level throw with the YAML path of the offending key. Required fields missing throws. Invalid enumerated values (e.g., unknown formatter type) throw with a message listing valid options.

## Testing strategy

- **Unit tests** on every class with non-trivial logic. Mandatory for: config loader, prompt template loader, version bump math, commit parsing, formatter output, logger redaction.
- **Integration test** for the full pipeline against a fixture Flutter repo with real git history, a mocked `LLMProvider`, and a mocked build step. This test is the V1 contract — if it passes, V1 is done.
- **No external-service calls in tests.** Every test runs offline. `AnthropicProvider` tests use a mock `http.Client`.

Test coverage is enforced by convention, not measurement. The acceptance criterion for each task explicitly lists the tests required.

## Blog arc

This project exists partly to generate material for a dev blog. Three planned posts, roughly corresponding to project milestones:

1. *"Automating Flutter release notes in six languages with Claude"* — drafted when Task 8 (generate notes + human review) is complete. The hook is the LLM-powered localization pipeline.
2. *"Designing a release pipeline I actually trust"* — drafted when the full V1 is done. About preflight gates, resumability, and the human-review pause.
3. *"Making it generic: what changed between shipnotes V1 and V2"* — drafted after using V1 on 2–3 real Cuando releases, before the V2 refactor.

Blog-worthiness is a real consideration when weighing design choices. Where a more elegant design would make for a worse post, elegance wins — but where two elegant designs exist, the one with more story is preferred.

## License

MIT. Permissive, no commercial restrictions. If the project grows into something commercially valuable, a later dual-license is possible but not planned.
