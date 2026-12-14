# shipnotes — Progress

This is the living status document for shipnotes. Claude Code updates it after every task. For architecture see `DESIGN.md`; for the task plan see `IMPLEMENTATION_PLAN.md`.

> **Note for readers (added 2026-12-14).** This is the working log, kept as it was written; entries are not revised after the fact. The repository was private until December 2026. Its history was rewritten on 2026-12-14 to change the author email, so every commit hash changed; hashes cited in this file were updated to the new ones at that time.

## Current status

**Phase:** **V1.0.0 declared and pushed 2026-05-31.** `pubspec.yaml` bumped `0.0.1 → 1.0.0`, `CHANGELOG.md` has its first release entry, README Status line updated, commit `chore: declare V1.0.0` tagged `v1.0.0` and pushed with `--follow-tags`. The V1 Readiness Audit is fully closed (0 blockers, 0 should-fix beyond the one V1.1 deferral).

**V1.0.1 declared 2026-09-10.** Patch release carrying one fix: `GitCommitSource.lastReleaseTag`'s default pattern anchored at the patch number (`^v\d+\.\d+\.\d+$`) while `CommitAndTagStep` writes tags as `v{version}` with the pubspec build number (`v1.0.1+4`). The docs said `v{version}` without stating whether `{version}` carries `+N`, and the two implementations resolved that in opposite directions. Consequence: the first release worked (no tags yet), but every release after it would have found no prior tag and silently generated notes from the whole history — wrong output, not a crash. The suite missed it because the source tests seed bare `vX.Y.Z` tags and the integration test performs a single release, so the previous-tag path was never exercised against a tag shipnotes itself wrote. Decision: tags keep the build number; the pattern was loosened to `^v\d+\.\d+\.\d+(\+\d+)?$` (`7e7368e`, with a regression test seeding the exact `+N` ladder and confirming `-version:refname` sort order). Docs pinned the tag format (`58f6150`), `pubspec.yaml` bumped `1.0.0 → 1.0.1` (`0d69978`), declaration surfaces updated and commit tagged `v1.0.1`. Found during recon ahead of the first real Cuando run, before any release had hit the bug.

**Deferred to V1.1 (not abandoned):** consistent exception classes — operational failures in `BuildStep`, `CommitAndTagStep`, and `GenerateNotesStep` still throw raw `StateError` rather than step-specific exception types. Internal code quality, not user-blocking.

**History:** All four Pre-V1 polish tasks landed (Windows process spawning, OutputFormatter ownership, robust length validation, parting message on abort/dry-run). All three V1 Readiness Audit blockers resolved 2026-05-28: dry-run correctness via the compute-early / write-late split, README install/invocation + Dart SDK requirement via the Getting Started section. Remaining should-fix items (load-time config validation, README scope honesty, first-touch polish) closed 2026-05-28 across the audit-closing commit arc.

## V1 Readiness Audit (2026-05-20)

Recon-only audit before declaring V1 and making the repo a portfolio piece.
Walked the path a stranger hits — README → install → credentials → config →
first run → failure modes — and listed every gap between the docs and the
code, plus everything a new reader would stumble on. **No fixes applied;
this is a punch list for triage.**

Severity: **blocker** (a stranger cannot complete a successful release
without me) / **should-fix** (rough edge that would cost confidence) /
**nice-to-have** (polish).

### 1. README first contact

- **[blocker / doc]** **No installation or invocation instructions.** A new
  user has no idea how to actually run shipnotes — no `dart pub get`, no
  `dart run bin/shipnotes.dart`, no `dart pub global activate`. The plan's
  Task 1 spec told the README *not* to include install/usage for the
  pre-alpha phase; that decision is out of date now that V1 is
  functionally complete. The "Configuration" section explains the API key
  and stops.
- **[should-fix / doc]** **README never points to `example/shipnotes.yaml`
  or explains that the CLI takes a config path.** A user only learns about
  the per-project YAML from DESIGN.md.
- **[should-fix / doc]** **Scope/non-goals not surfaced.** DESIGN.md lists
  them; README doesn't. A reader sees "Automated release preparation for
  Flutter apps" and might reasonably expect iOS support, automatic Play
  upload, or App Store integration before discovering the V1 limits.
- **[should-fix / doc]** **"What it does" lists `upload` as a step without
  noting it's stubbed.** The Status line covers it loosely ("V1 in
  development") but not specifically.
- **[nice-to-have / doc]** First paragraph says *what*; *who it's for* and
  *what problem it solves* live in the "Why" section. Tightening so the
  one-liner is self-contained would help cold readers.

### 2. Install + prerequisites

- **[blocker / doc]** **Dart SDK requirement not stated in README.**
  `pubspec.yaml` constrains `sdk: '>=3.5.0 <4.0.0'` but the README never
  mentions Dart at all. A new user doesn't know what runtime they need.
- **[should-fix / doc]** **No invocation guidance.** V1 implicitly targets
  `dart run` (per Task 0 review answer 4 / "Follow-up work" section),
  but the README doesn't say so. AOT compile would break asset loading
  for prompts — worth telling users not to try it.
- **[should-fix / doc]** **No mention that the target project needs `git`,
  `dart`, and typically `flutter` on PATH.** Preflight invokes all three;
  the failure mode if any is missing is buried.

### 3. Credentials

- **[no issue]** `SHIPNOTES_ANTHROPIC_KEY` is consistent across README,
  `.env.example`, `lib/src/llm/anthropic_provider.dart`,
  `lib/src/steps/preflight.dart`, DESIGN.md, IMPLEMENTATION_PLAN.md, and
  tests. The only `ANTHROPIC_API_KEY` mentions are intentional
  explanatory references ("tool-scoped name; do not use the generic
  ANTHROPIC_API_KEY"). No stale references.
- **[no issue]** Missing-key error is multi-line, actionable, includes
  platform-specific setup syntax and the provisioning URL. Shared
  `missingKeyMessage` constant keeps the provider's constructor check and
  preflight's env check in sync.

### 4. Configuration

- **[no issue]** `example/shipnotes.yaml` loads cleanly — the
  `max_chars_per_locale` line was removed in the polish task; the
  config-loader smoke test covers it.
- **[should-fix / doc]** **`example/shipnotes.yaml` has almost no
  comments.** Two comment lines total (header + V2 upload placeholders).
  Every other field is bare. A user filling this in doesn't know which
  fields are required vs. defaulted, valid enum values for
  `formatter`/`type`/`provider`, or what `arb_template` should be. The
  doc comments live in `lib/src/config.dart` but a user writing YAML
  won't open that file.
- **[should-fix / doc]** **Required vs. optional fields not
  distinguished.** Every field is present in the example. A user can't
  tell that `arb_directory` is optional or that `pipeline.*` flags
  default to true.
- **[nice-to-have / code]** **Generic unknown-key error doesn't list
  valid keys.** `'Unknown key(s): foo'` locates the problem but doesn't
  help fix typos. The dedicated migration error for
  `max_chars_per_locale` is friendlier — that pattern is worth
  generalizing.

### 5. First-run experience

- **[blocker / both]** **No safe-test path for a first-time user.** A
  stranger who points shipnotes at their real Flutter app and runs it
  with `--dry-run` will still:
  - Bump the version in `pubspec.yaml` on disk (no dry-run gate in
    `VersionBumpStep`).
  - Spend real Anthropic tokens on the LLM call (no dry-run gate in
    `GenerateNotesStep`).
  - Write `release_notes/v{version}/` files to disk.

  Only `CommitAndTagStep` and `BuildStep` actually short-circuit under
  `--dry-run`. The parting message documents cleanup, but the LLM call
  has already cost money. The plan's "skip side effects where possible"
  is technically met, but there's no on-ramp documented or built for "try
  this safely before pointing at your real release."
- **[should-fix / code]** **`--help` output omits the positional config
  path argument from `parser.usage`.** The "Usage: shipnotes
  [path/to/shipnotes.yaml] [options]" header is printed manually before
  the args body, but a user reading just the args block won't see the
  positional documented. `package:args` doesn't auto-render positionals;
  the wrapper text is the only mention.
- **[should-fix / code]** **No `--version` flag.** Conventional for
  CLIs; trivial to add.
- **[should-fix / code]** **Missing-config error is bare.** "Config file
  not found: shipnotes.yaml" — no hint to copy `example/shipnotes.yaml`
  or check the README.
- **[no issue]** Every flag in `--help` (`--version-bump`, `--force`,
  `--force-step`, `--verbose`, `--dry-run`, `--skip-confirmation`,
  `--allow-over-limit`, `--help`) maps to real code behavior. The code
  doesn't accept any undocumented flag.

### 6. Unhappy paths

- **[no issue]** Missing API key, malformed config, missing required
  field, invalid enum, dirty git tree, wrong branch, ARB mismatch — all
  produce labeled errors with the YAML path / check name / actionable
  hint. Preflight accumulates failures and reports them as one summary,
  not first-fail.
- **[no issue]** Unknown config key for the specific
  `max_chars_per_locale` case gets a dedicated migration message. Other
  unknown keys hit the generic message (see §4).
- **[should-fix / code]** **Most step exceptions are raw `StateError`.**
  Build failure surfaces at the top level as
  `"Bad state: Build failed (exit N) — stdout:... stderr:..."`. The
  content is good; the `Bad state:` prefix reads as a Dart-internal
  error to a non-Dart user. Custom exception classes (like
  `PreflightException`, `HumanReviewAborted`) read more cleanly. Pattern
  is inconsistent across steps.
- **[should-fix / code]** **`--force-step=foo` validation prints a bare
  stderr line with no usage hint.** Inconsistent with the
  `FormatException` path, which also prints `parser.usage`.

### 7. Doc-vs-code drift

- **[should-fix / both]** **Pre-V1 polish features aren't in any
  user-facing doc.** README never mentions `--allow-over-limit`, the
  parting message, per-step timing markers, or the LLM length-retry
  behavior. DESIGN.md was updated for the formatter length-ownership
  change but not for auto-retry, parting message, timing, or
  `--allow-over-limit`. A user reading DESIGN.md gets an out-of-date
  picture of several runtime behaviors.
- **[should-fix / doc]** **DESIGN.md §The release pipeline says "ARB
  consistency check passes" as a flat preflight step.** Code behavior
  is conditional on `run_arb_consistency_check && arb_directory != null`
  — the doc is silent on the conditional.
- **[should-fix / code]** **`SummarizeStep`'s doc comment promises a
  behavior that never landed.** Comment says: "the plan also asks that
  this step run even if a prior step failed... the CLI layer (Task 11)
  is the natural place to bridge this..." `bin/shipnotes.dart`'s catch
  block never invokes Summarize. Either wire it up or remove the
  aspirational comment.
- **[nice-to-have / doc]** `IMPLEMENTATION_PLAN.md` describes itself as
  "immutable" but has Pre-V1 polish task entries appended. Reasonable in
  practice; flagging because a reader running into both statements may
  be momentarily confused.

### 8. Embarrassment check

- **[no issue]** No `TODO`/`FIXME`/`XXX`/`HACK` comments in `lib/` or
  `bin/`. (Grep finds only meta-instructions inside the planning docs.)
- **[no issue]** No commented-out code blocks.
- **[no issue]** Tests are named meaningfully — no `test1`-style names.
- **[no issue]** LICENSE attribution is `coranglais`, the user's
  handle, not a TODO placeholder.
- **[should-fix / doc]** **`CHANGELOG.md` only has `## [Unreleased]`
  with no entries.** For a portfolio repo claiming V1-ready, an empty
  changelog reads as "never finished the housekeeping." Either add a
  1.0.0 entry covering V1 when ready, or be explicit about pre-release
  status.
- **[nice-to-have / code]** **`pubspec.yaml` still has
  `version: 0.0.1`.** When V1 declares, this should bump to `1.0.0`.
- **[nice-to-have / doc]** **DESIGN.md's "Blog arc" section is fine
  for a personal project but telegraphs "exists partly to produce blog
  posts" to a portfolio reviewer.** Subjective; reasonable to leave.

### Summary

- **Blockers: 0** (down from 3 — all resolved 2026-05-28; see
  "Resolved" sections below).
- **Should-fix: 1 open** (down from ~12 — all other should-fix items
  resolved 2026-05-28). Remaining open: consistent exception classes
  (raw `StateError` from operational failures in `BuildStep`,
  `CommitAndTagStep`, `GenerateNotesStep`) — deferred to V1.1 as
  internal code quality, not user-blocking. Also deferred (not
  abandoned): populating `CHANGELOG.md` with a 1.0.0 entry when
  pubspec.yaml bumps from `0.0.1`.
- **Nice-to-have: ~4.**

**One-line assessment:** V1 is close on code and not close on docs —
the code is functionally complete and the unhappy paths are mostly
clean, but the README is the main thing keeping a stranger from
succeeding (it documents the API key and not much else). Two or three
focused doc passes (install + invocation, config field reference,
scope honesty about non-goals + stubbed upload) plus closing the
dry-run safety gap would clear the runway.

### Resolved (2026-05-28) — Load-time config validation

`fix: validate locales and arb pairing at config load`. Two checks
moved from runtime to `ShipnotesConfig.load`:

- **Unknown locale codes** — `localeNames` extracted from
  `GenerateNotesStep` to a shared `lib/src/llm/locale_names.dart`
  constant so `OutputConfig._fromYaml` can validate against the same
  source of truth. Adding a locale is now a single-edit change.
  Error names the offending code(s), lists the supported set, and
  points at the file to edit. The runtime check in
  `GenerateNotesStep` is kept as defense-in-depth for direct
  constructor use (tests hand-build `OutputConfig`).
- **`arb_directory` without `arb_template`** — pairing check added
  to `PipelineConfig._fromYaml`. Error names both fields and offers
  both sides of the fix.

Tests: two new cases in `config_test.dart`. 144 tests pass.

### Resolved (2026-05-28) — README scope honesty

`docs: surface upload-stub and scope limits in README`. Two small
additions:

- "What it does": qualified `upload` as `upload (stubbed in V1 —
  see below)` so the limitation lands in the same sentence as the
  pipeline list.
- New "What it doesn't do" section between "Why" and
  "Prerequisites" — Flutter/Android only, no iOS/App Store, no
  CHANGELOG parsing, no ARB/translation management beyond release
  notes, not a general CI tool, not a multi-project orchestrator,
  Anthropic-only LLM, upload-is-manual. Single paragraph, plain
  language. Pulled from DESIGN.md §Non-goals.

### Resolved (2026-05-28) — First-touch polish sweep

`fix: small first-touch UX improvements`. Five items bundled — each
too small for its own commit, all in the same "first invocation
shouldn't feel rough" category:

- **`--version` / `-V` flag.** Added to the arg parser; prints
  `shipnotes <version>` and exits 0. Version sourced at runtime
  from `pubspec.yaml` via `Isolate.resolvePackageUri` (mirroring
  the prompt-asset loading pattern in `PromptTemplate.loadFromAsset`),
  so a `pubspec.yaml` version bump propagates automatically with no
  drift. Falls back to `'unknown'` under AOT compile rather than
  crashing. Helper lives in `lib/src/version.dart` so it's
  unit-testable; new `test/version_test.dart` asserts the helper
  returns the value declared in `pubspec.yaml`.
- **Friendly missing-config error.** Bare `Config file not found:
  ...` replaced with a multi-line message that names the path
  tried, suggests copying `example/shipnotes.yaml`, and points at
  the README's "Configure your project" section.
- **Inline comments in `example/shipnotes.yaml`.** One comment
  block per section header marking required vs optional, plus
  brief field purpose where non-obvious. Sparing — README is still
  the source of truth.
- **`--force-step=foo` error consistency.** Bespoke `int.tryParse`
  validation path now prints `parser.usage` after the error line,
  matching the existing `FormatException` path for arg-parse errors.
- **Double-prefix error messages.** New `_formatException` helper
  strips the runtime-type prefix from exception `toString` output,
  so `error: PreflightException: Preflight failed: tests` becomes
  `error: Preflight failed: tests`. Raw Dart errors whose
  `toString` doesn't follow the `TypeName: ` convention (e.g.,
  `StateError`) are unchanged — that's part of the consistent-
  exception-classes work tracked for V1.1.

145 tests pass (was 144 + 1 new). `dart analyze` clean; `dart
format` clean.

**V1 readiness audit closed.** Blocker count 0/3; should-fix count
~12 → 1 (the remaining item is internal code quality, deferred to
V1.1). shipnotes is ready for V1 declaration — version bump from
`0.0.1` to `1.0.0` in `pubspec.yaml`, a `1.0.0` entry in
`CHANGELOG.md`, and the push.

### Resolved (2026-05-28) — `--dry-run` is now actually safe

The dry-run blocker was more than a transparency issue — recon found a
latent correctness footgun: `VersionBumpStep` wrote `pubspec.yaml` at
step 2 unconditionally, so a dry-run mutated pubspec on disk, and a
subsequent real run could either skip via stale state and produce a
tag/content mismatch, or `--force` and double-bump.

Fix landed in two commits:

1. `refactor: split version bump into compute-early / write-late`
   - `VersionSource` gains `nextVersion(VersionBump)` (compute only);
     `bumpVersion` deprecated, kept for backwards compatibility.
   - `VersionBumpStep` calls `nextVersion`, writes nothing.
   - `CommitAndTagStep` calls `writeVersion` immediately before
     `git add pubspec.yaml`, so the file mutation is atomic with the
     commit that stages it.
   - `Pipeline` skips state read and write under `--dry-run` — a
     dry-run is a stateless preview that never poisons the real-run
     resume cache.
   - `PreflightStep` suppresses the `.gitignore` prompt under
     `--dry-run`.
   - `GenerateNotesStep` redirects output to a self-cleaning
     `.shipnotes/dry-run/` under `--dry-run`. The version number still
     appears in the notes content (via the prompt template); only the
     on-disk path differs.
   - Tests: split-mode coverage on `PubspecVersionSource`; new
     regression test in the integration suite that proves dry-run +
     real run yields a single bump with a matching tag (the exact
     scenario that caused the prior footgun).

2. `docs: document dry-run behavior accurately`
   - New "Dry-run" section in README.
   - `--help` text for `--dry-run` describes the real behavior (still
     spends tokens; writes to `.shipnotes/dry-run/`).
   - Runtime notice when `--dry-run` is passed, before the pipeline
     starts.
   - DESIGN.md §The release pipeline updated for the compute-early /
     write-late model; §State documents stateless-preview semantics.

All 141 tests pass; `dart analyze` and `dart format` clean.

**Deferred — explicitly not built in V1:**

- A cheap/no-token dry-run (`--no-llm`-style preview that skips the
  Anthropic call). Reasonable future feature; current dry-run still
  spends tokens because real notes are needed to make the preview
  meaningful.
- Optional dry-run resumability via an isolated
  `.shipnotes/dry-run-state/` directory. Not built because the
  stateless-preview model is simpler and there's no demonstrated need
  yet.

### Resolved (2026-05-28) — Doc-drift sweep + SummarizeStep comment

Two commits closing the doc-drift should-fix cluster from the V1
readiness audit, plus the SummarizeStep aspirational-comment finding.

1. `docs: rewrite SummarizeStep comment to match current design`
   - The old comment described an "always run on failure" semantic from
     the original plan that never wired up. The parting message in
     `bin/shipnotes.dart` organically took over the failure-path role
     during pre-V1 polish — it surfaces a structured "what was written
     but not committed" list with a cleanup recipe, which is more
     actionable than a partial summary box would be.
   - New comment describes the success-path role (what the step
     actually does), explains the inputsFor nonce, and explicitly names
     the parting message in `bin/shipnotes.dart` as the failure-path
     UX so a future contributor doesn't re-ask the question.
   - **Decision: rewrite the comment, do not wire the code.** Wiring
     `SummarizeStep` into the failure path would have required a
     `PipelineFailure` exception carrying partial outputs or a callback
     hook on `Pipeline.run`; the value was low given the parting
     message already covers the actionable user need on failure.

2. `docs: bring README and DESIGN.md current with pre-V1 polish features`
   - **README** — added two short paragraphs at the end of "First run":
     length budgets / LLM retries / soft fall-through / how
     `--skip-confirmation` interacts with `--allow-over-limit`; the
     parting message + cleanup recipe on mid-pipeline abort. Updated
     the `--skip-confirmation` row in the Flags table to call out that
     it does NOT bypass the length-budget check (a CI user's likely
     wrong assumption corrected at the right place).
   - **DESIGN.md** — added §Observability (per-step timing markers,
     interactive-step exception, live subprocess output for `flutter
     test` and the build command). Updated §The release pipeline
     step 1 (dart test / flutter test auto-dispatch + ARB skip
     condition), step 4 (retry behavior + soft fall-through), step 5
     ($EDITOR, post-confirmation length-budget enforcement), step 6
     (annotated tag, `--follow-tags`). Updated §State and resumability
     with the parting-message mechanism and its derived-cleanup-target
     safety property. Tightened §Architectural principles "Secret-safe"
     (redaction is an opt-in helper, not an automatic filter — current
     reality), expanded the "File-driven configuration" CLI flag list
     to include `--force-step` and `--allow-over-limit`. §Configuration
     wording updated: "unknown keys at any nesting level throw"
     (matches Task 2's plan amendment).
   - **`--help`** — `--verbose` description tightened to mention
     captured subprocess output for silent-capture call sites.

**Discovered drift not in audit scope, flagged for triage:**

- `bin/shipnotes.dart:163-169` still calls `_printParting` after a
  successful dry-run with the context `"Dry run complete. No commits
  made."`, but `_printParting` short-circuits when `hasArtifacts` is
  false, and after the dry-run state-isolation fix (commit `79e2197`)
  dry-runs never write the state files the parting message inspects.
  Net effect: the success-path dry-run parting message is effectively
  dead code — the user sees only the startup "Dry-run mode:" notice,
  not a closing "Dry run complete." line. Behavior is reasonable
  (startup notice already covers the preview destination), but the
  dead-code path is worth deleting or repurposing. **Resolved
  2026-05-28** via `fix: print dry-run summary instead of silent exit`
  — see the "Dry-run closing summary" section below.

### Resolved (2026-05-28) — Dry-run closing summary

Replaced the dead `_printParting(...)` call on the dry-run success
path with `_printDryRunSummary(logger, result)`, which pulls the
preview details directly from `PipelineResult.stepOutputs` (no
state-file inspection — dry-runs don't write state). The closing
block surfaces:

- A clear `Dry run complete` headline.
- The computed next version with the previous version for context,
  plus an explicit note that pubspec.yaml was NOT modified.
- The list of preview-note paths in `.shipnotes/dry-run/`.
- A reminder that no commit/tag/push/build/upload happened.
- A pointer to re-run without `--dry-run` when ready.

`_printParting` itself is unchanged — still serves the failure-path
and real-run abort cases.

**Discovered while implementing — flagged for triage, not fixed here:**

- `SummarizeStep` prints a `Release summary` box as the pipeline's
  step 9 under `--dry-run` too, and it reads `tag` from
  `commit_and_tag`'s outputs (set to `v{version}` in the dry-run
  branch even though no tag was actually created) and `artifact` from
  `build`'s outputs (set to the would-be path with
  `artifact_size_bytes: 0` even though no artifact exists). Net
  effect: the user sees a mildly misleading "Release summary" box
  immediately before the new "Dry run complete" closing block. My
  closing block now provides the corrective final word, but a clean
  fix would gate the misleading lines on `dry_run != true` inside
  `SummarizeStep` (a one-method edit). **Resolved 2026-05-28** via
  `fix: stop SummarizeStep printing phantom data under dry-run` —
  see the corresponding "Resolved" section below.

### Resolved (2026-05-28) — SummarizeStep no-op under dry-run

`SummarizeStep.run` now early-returns `const {}` when
`context.options.dryRun` is true. The closing UX under `--dry-run` is
fully owned by `_printDryRunSummary` in `bin/shipnotes.dart`, which
has accurate visibility into what the dry-run *would have done*.
Approach 1 from the prompt (suppress the whole block) was clearly
cleaner than approach 2 — the only fields that would survive a
line-by-line gate are Version and Release notes, both of which
the dry-run closing summary in bin already prints with clearer
framing ("Version preview" + "pubspec.yaml NOT modified" vs. just
"Version").

Pipeline still emits `==> summarize` / `<== summarize (0.0s)`
markers around the empty body, so the step is visible in the log
without producing any content of its own. Pipeline-orchestration
changes were not required.

Test: a new case in `summarize_test.dart` constructs a dry-run
`StepContext` with phantom `tag`/`artifact_path` outputs and asserts
`run()` returns empty and writes no `Release summary`, `Tag:`, or
`Artifact:` content to the logger. 142 tests pass total (was 141).

### Resolved (2026-05-28) — README Getting Started

Two of three blockers were the same fix: README documented credentials
and nothing else. Now there's a Getting Started flow grounded in the
actual code (re-read for every fact — SDK constraint from
`pubspec.yaml`, flag list from `bin/shipnotes.dart`, config fields from
`lib/src/config.dart` + `example/shipnotes.yaml`, runtime behaviors
from the step implementations).

New README sections, in order:

- **Prerequisites** — Dart SDK 3.5.0+ (< 4.0.0), a Flutter project with
  the expected layout, an Anthropic API key.
- **Install** — clone + `dart pub get`. The implicit `dart run`
  invocation contract from PROGRESS's follow-up note is now in the
  README.
- **Credentials** — `SHIPNOTES_ANTHROPIC_KEY` (existing content,
  retitled and expanded to mention the friendly missing-key error).
- **Configure your project** — required vs. optional fields from
  `example/shipnotes.yaml`, the 6-locale built-in map limit,
  `arb_directory` + `arb_template` pairing rule, the formatter-owned
  500-char limit.
- **First run** — dry-run + `--skip-confirmation` as the on-ramp,
  then the real-run invocation with what the human-review pause does.
- **Flags** — table covering every flag the code accepts. Includes
  `--allow-over-limit` (a polish-task addition that had been invisible
  to doc-only readers).

Single commit: `docs: add Getting Started to README`. Tests
unchanged (141 passing); `dart analyze` and `dart format` clean.

**Editorial flags for human review:**

1. **Tagline + "What it does" + "Why" left untouched.** The audit's
   §1 "What shipnotes is" finding said the first paragraph should
   say *what / who / what problem* together; the current tagline is
   what-only and "Why" carries the audience + problem. Reasonable to
   either tighten the tagline to subsume "What it does" or leave the
   three-section flow as-is. Worth a human pass.
2. **Install path documents only `dart run` from a clone.** Did NOT
   document `dart pub global activate --source path .` — strictly
   accurate to the PROGRESS follow-up note ("V1 explicitly targets
   `dart run`") and to what the V1 acceptance test exercises, but
   `pub global activate` would likely work too since asset loading
   uses `Isolate.resolvePackageUri` and that survives `pub global
   run`. Untested. Conservative choice; could be revisited if a user
   wants a globally-installed `shipnotes` command.
3. **Surprises surfaced while writing.** The 6-locale built-in map
   limit (`en, es, fr, ca, ru, cs`) is real friction — a user
   configuring `de` discovers it at step 4 of their first run, not
   at config-load time. The README mentions it under Configure so
   the discovery happens early. Likewise the `arb_directory` +
   `arb_template` pairing requirement: error fires inside preflight,
   not inside config validation. Both are runtime-not-load-time
   checks; both are now flagged in the doc but not changed in code.
   Either could be promoted to config-load validation later if it
   matters.

## Task status

| # | Task | Status | Completed |
|---|---|---|---|
| 0 | Plan review | Done | 2026-04-18 |
| 1 | Repo scaffold | Done | 2026-04-23 |
| 2 | Config loader | Done | 2026-04-23 |
| 3 | Logger | Done | 2026-04-23 |
| 4 | Commit and version sources | Done | 2026-04-23 |
| 5 | LLM provider and prompt template | Done | 2026-04-23 |
| 6 | Output formatter | Done | 2026-04-23 |
| 7 | Pipeline, step base, state | Done | 2026-04-23 |
| 8 | Steps 1-3 (preflight, version, commits) | Done | 2026-04-23 |
| 9 | Steps 4-5 (generate notes, review) | Done | 2026-04-23 |
| 10 | Steps 6-9 (tag, build, upload stub, summary) | Done | 2026-04-23 |
| 11 | CLI entry + integration test | Done | 2026-04-23 |

## Task 0 Review

Read DESIGN.md and IMPLEMENTATION_PLAN.md end-to-end. The plan is coherent and thorough; the items below are the points worth resolving (or at least acknowledging) before Task 1 begins.

## Human Answers (Task 0)

All seven questions are answered below. Proceed with Task 1 after reading.

1. **build_runner:** Drop it from dev_dependencies. Correctly identified 
   as unused. Take option (a).

2. **Unknown nested keys:** Throw at every level, not just top-level. 
   Update Task 2's spec to reflect this and add a test case covering a 
   nested unknown key. Strict validation everywhere.

3. **Version bump with no build number:** Preserve the input shape. 
   `1.2.3` → `1.2.4` (no build number introduced). `1.2.3+5` → `1.2.4+6`. 
   Your recommended behavior is correct.

4. **Prompt asset resolution / AOT:** V1 explicitly targets `dart run` 
   invocation. Add a note to Follow-up work in PROGRESS.md: "AOT-compiled 
   distribution requires a different asset-loading strategy (likely 
   prompts compiled into Dart source, or bundled alongside binary). 
   Address when approaching V2 / pub.dev publication." Your analysis is 
   correct; don't solve it in V1.

5. **.shipnotes/ gitignore prompt (DESIGN/Task 8 inconsistency):** 
   DESIGN.md is authoritative here. Fold the behavior into Task 8's 
   PreflightStep: soft check that runs interactively, asks once per 
   repo, exempt under `--skip-confirmation`. If the user declines, 
   preflight does not fail — just logs a warning and continues. Treat 
   this as a plan amendment rather than ambiguity: IMPLEMENTATION_PLAN.md 
   Task 8 should be updated to list this check alongside the others. 
   Note the amendment in PROGRESS.md.

6. **Unknown locale codes:** Throw with a clear message listing the 
   unknown code and instructions to add it to the map. Take option (a). 
   Fail loud matches the plan's general stance.

7. **Integration test build override:** Take option (a) — fixture's 
   shipnotes.yaml overrides `build_command` to a benign command like 
   `touch build/app/outputs/bundle/release/app-release.aab` (with 
   appropriate mkdir -p). Keeps Pipeline's public surface unchanged, 
   uses the real config path. Correct instinct.


## Task 2 preflight

Confirming Task 0 answer #2: yes, throw on unknown keys at every nesting 
level, not just top-level. Add a test case covering a nested unknown 
key. This is a plan amendment — Task 2's spec in IMPLEMENTATION_PLAN.md 
should be read as "unknown keys at any level throw."

### On the design decisions section

Reviewed the three design decisions you flagged. All three are intentional 
and correct — proceed without change.

### On the assumptions section

All five assumptions are correct. Proceed with them:

1. Cross-platform (Windows/macOS/Linux) is required. Use `Process.run` 
   with arg lists, not shell strings. `package:path` for path handling.

2. Flutter toolchain is NOT required to run shipnotes' own tests. Mock 
   flutter-invoking paths in tests.

3. All subprocesses (git, dart, flutter) run with `workingDirectory:` 
   set to the target repo's root, not shipnotes' own directory. This 
   is the natural CLI convention.

4. Config path resolves relative to the invoking cwd. Standard.

5. Integration test uses `addTearDown` for cleanup — runs even on 
   test failure. Correct.
   
Proceed with Task 1. Ping if anything else surfaces.


### `pubspec.lock` — commit it

**Decision: yes, commit `pubspec.lock`. No reason to deviate from the plan's tentative position.**

Current Dart convention (as of 2026): commit the lockfile for applications and CLI executables; don't commit it for libraries that are consumed as dependencies by other Dart packages. shipnotes is a CLI tool, not a consumable library — its public `lib/` surface exists mostly to make testing and V2 refactoring easier, not to be depended on. Committing the lockfile gives reproducible builds across machines and CI. Even if shipnotes later publishes to pub.dev as a globally-activatable executable, pub ignores the app's lockfile when resolving downstream dependencies, so leaving it committed causes no harm.

The `.gitignore` in Task 1 already has an explanatory comment about this, which is the right place for it.

### Ambiguities worth resolving before the relevant task

1. **Task 1 — `build_runner` in dev_dependencies.** The plan lists `build_runner` but I cannot find a single use of code generation anywhere in the plan (no `@JsonSerializable`, no `.g.dart` files, no freezed/json_serializable/mocktail_gen mention). `mocktail` does not require `build_runner`. Options: (a) drop it from dev_dependencies as unused, (b) keep it because a later task will use it and I just can't see where yet. Recommend (a) unless there's a reason I'm missing.

2. **Task 2 — unknown keys at nested levels.** The plan says "Unknown top-level keys throw." It is silent on nested keys (e.g., unknown key under `app:` or `pipeline:`). For symmetry and better error surfacing, I'd recommend throwing on unknown keys at every level, but will follow whichever position you confirm. Current plan as written would let nested typos pass silently.

3. **Task 4 — pubspec version bump with no build number.** The plan says "Build number is optional in input; always incremented by 1 in any bump," and lists a test "version with no build number still bumps correctly." Ambiguous: does `1.2.3` (no `+N`) become `1.2.4` (no build) or `1.2.4+1` (introduce a build)? Cuando's pubspec will always have a build number in practice, so this mostly matters for tests. Recommend: if the input has no build, the output has no build (don't introduce one). Will implement that way unless corrected.

4. **Task 5 — prompt asset resolution when compiled.** `PromptTemplate.loadFromAsset` uses `package:path` to resolve `lib/src/llm/prompts/release_notes.prompt`. This works under `dart run` and `dart test` via package_config.json, but `dart compile exe` produces a self-contained binary that cannot read files out of the source tree. V1 constraint is implicitly "invoke via `dart run`" — worth making that explicit, and worth treating AOT-compiled distribution as V2 follow-up work. (I'll note this in Follow-up below.)

5. **Task 8 vs DESIGN.md — `.shipnotes/` gitignore prompt.** DESIGN.md §State says: *"The `.shipnotes/` directory is added to the target repo's `.gitignore` by the preflight step if not already present (with the user's permission — preflight asks once per repo)."* Task 8's PreflightStep requirements do not mention this behavior. Which is authoritative? I'd recommend folding it into Task 8's preflight checks (as a soft check that asks interactively, exempt under `--skip-confirmation`).

### Questionable design decisions

None that I'd push back on hard. The ones I considered and concluded are fine:

- **Commit + tag + push in a single step (6).** Coupled failures are easier to reason about than a half-pushed state; resumability + `--dry-run` mitigates risk.
- **No retry logic in `AnthropicProvider`.** Pipeline resumability + human review pause is the right layer for retry behavior — don't bury it under the HTTP client.
- **Prompts as plain text assets.** Cleanly aligned with the blog-arc rationale in DESIGN.md.

### Assumptions I'm making

If any of these are wrong, flag them before I start Task 1:

- Primary dev machine is Windows (per the session environment), but the tool must work on macOS/Linux too. `Process.run` + `package:path` should handle this; I'll avoid shell-specific syntax in any internal commands.
- Tests do not require a working `flutter` toolchain. Any flutter-invoking code path in tests is mocked or overridden via config.
- `PreflightStep`'s `dart test`/`flutter test` runs in the **target** repo's working directory, not shipnotes'. Same for `dart analyze`, `dart format --set-exit-if-changed`, and git commands throughout the pipeline.
- The `ShipnotesConfig.load` path resolution is relative to the invoking cwd, not to the shipnotes binary location.
- Integration test uses a temp directory that is fully torn down after, including removing any git state, even on test failure (via `addTearDown`).

### No other open questions.

## Open questions

*(None active. All seven items from the Task 0 review have been answered and applied — see "Human Answers (Task 0)" above and "Notes and deviations" below.)*

## Notes and deviations

- **Plan amendment (2026-04-23):** Per Task 0 review answer 5, IMPLEMENTATION_PLAN.md Task 8 has been updated to include the `.shipnotes/` gitignore soft check in PreflightStep's check list, and the test minimum for `test/steps/preflight_test.dart` was raised from 6 to 8 to cover the prompt-add, prompt-decline, and skip-confirmation branches. DESIGN.md §State was the authoritative source for this behavior.
- **Task 1 (2026-04-23):** `build_runner` was dropped from `dev_dependencies` per Task 0 review answer 1. The `LICENSE` file was already present at session start with the user's preferred copyright attribution (`coranglais`); left as-is rather than overwriting with the plan's placeholder. Dart stub files use `/// doc\nlibrary;` pattern so `dangling_library_doc_comments` (in `package:lints/core.yaml`) does not fire. Acceptance commands all pass: `dart pub get` resolves, `dart analyze` reports no issues, `dart format .` reports 0 changes, `dart run bin/shipnotes.dart` prints and exits 0.
- **Plan amendment (2026-04-23, Task 2):** Per Task 0 review answer 2 (reconfirmed in the Task 2 preflight note), IMPLEMENTATION_PLAN.md Task 2 now requires unknown keys at any nesting level to throw (not just top-level). Test minimum bumped from 6 to 7 to cover a nested unknown key case (`app.foo: bar`). `ConfigException.path` tracks the YAML path of the offending key so error messages point at the right section.
- **Task 2 (2026-04-23):** Implemented `lib/src/config.dart` with typed classes for every section, defaults applied at load time, and strict unknown-key enforcement at every nesting level via an internal `_Section` helper. 7/7 tests pass. The upload V2 placeholder fields in `example/shipnotes.yaml` are commented out so strict validation does not fire on them in the smoke test.
- **Task 3 (2026-04-23):** Implemented `lib/src/logger.dart` with `LogLevel` enum and `Logger` class. TTY detection: colors enabled only when no custom sink is passed AND `stdout.hasTerminal` — passing any custom sink disables colors (the unified rule satisfies both the DESIGN requirement and the test that injects a non-TTY sink). `warn`/`error`/`failure` go to stderr; `debug`/`info`/`step`/`success` go to stdout. `step`/`success`/`failure` are semantic outputs and ignore level filtering. Redaction uses case-insensitive regex `/key|secret|token|password/`. Added an optional `errorSink` constructor parameter (additive, non-breaking) to keep the class testable for warn/error later; the spec's signature only listed `sink`. 6/6 tests pass (min was 4).
- **Plan amendment (2026-04-23, Task 4):** Per Task 0 review answer 3, IMPLEMENTATION_PLAN.md Task 4's PubspecVersionSource requirement clarified: output preserves input shape — build number incremented by 1 if present, absent if input has none. The original "always incremented by 1 in any bump" wording was ambiguous for the no-build case.
- **Task 4 (2026-04-23):** Implemented the four source files. **Deviation from the literal plan spec:** the plan specified a null-byte (`\x00`) field separator for `git log --format=...`. This truncates the `--format` arg on Windows (and also on POSIX in theory — argv strings are NUL-terminated). Switched to `\x1f` (ASCII Unit Separator) for fields and kept `\x1e` (Record Separator) for records; both are control characters that don't appear in real commit messages. `Commit.type` regex handles `type:`, `type(scope):`, `type!:`, `type(scope)!:` (conventional-commits with breaking-change marker). `PubspecVersionSource` uses two regexes: `_versionLinePattern` for finding/replacing the version line in pubspec content (preserves surrounding content and line endings via a trailing whitespace capture), and `_semverPattern` for parsing a standalone version string in `bumpVersion`. Tests: 7 git_commit_source (min 5), 6 pubspec_version_source (min 5); all 26 tests in the suite pass.
- **Task 5 (2026-04-23):** Implemented the three LLM files. `PromptTemplate` uses a single regex for `{{name}}` placeholders; `render()` collects all missing variables and throws once with an alphabetized list (more useful than failing on the first one). `loadFromAsset` uses `Isolate.resolvePackageUri` with a `package:shipnotes/...` URI — paths must start with `lib/` (the method strips that prefix and re-prepends the `package:` form). **AnthropicProvider design decision:** added an optional `environment` constructor parameter to make the env-var path testable without mutating `Platform.environment` (which is read-only in Dart). The plan said "API key from ANTHROPIC_API_KEY — throw a clear error if unset"; the additional parameter is testability-additive and doesn't change the default behavior. The "throws before any HTTP call" requirement is satisfied by resolving the key in the constructor initializer list, before any `complete()` call can happen. Tests: 9 prompt_template (min 5), 6 anthropic_provider (min 4). All 41 tests in the suite pass.
- **Task 6 (2026-04-23):** Implemented `lib/src/formatters/output_formatter.dart` (interface) and `lib/src/formatters/play_store_formatter.dart`. `PlayStoreFormatter` takes an optional `baseDirectory` constructor parameter (defaults to `Directory.current.path`) so tests write into a temp directory instead of the cwd. Character-budget validation runs before any file I/O, so an over-limit locale aborts the whole write — no partial outputs. Directory creation uses `Directory.create(recursive: true)` which is idempotent. Tests: 5 tests (min 5) cover content round-trip, `{version}` and `{locale}` interpolation, over-limit diagnostic + no partial writes, returned file list, deep-directory creation. All 46 tests in the suite pass.
- **Task 7 (2026-04-23):** Implemented `step.dart`, `state.dart`, `pipeline.dart`. **Design decisions beyond the plan's literal contract (all additive, noted here to track):** (1) `StepContext` gained a `workingDirectory` field — steps need to know where the target repo lives to run git/dart subprocesses; (2) `Step` gained an `inputsFor(StepContext)` method (default: empty map) so each step declares the config/option values that affect its result, which is the natural way to implement the plan's "inputs_hash is a stable hash of config + CLI args that affect this step"; (3) `StepOptions` includes `versionBump` (`VersionBump` enum) and `forceFromStep` (`int?`) in addition to the plan's `force`/`dryRun`/`skipConfirmation` so every Task 11 CLI flag has a home; (4) `Pipeline` constructor takes a required `workingDirectory` named parameter for the same reason as (1); (5) `Pipeline.run` accepts an optional `StateStore` for test injection. **Hash algorithm:** no cryptographic dep added; `computeInputsHash` canonically-sorts map keys (recursively) and returns `jsonEncode` of the result. Equal inputs → equal strings; not compact but deterministic and dep-free. Tests: 9 state (min 4), 6 pipeline (min 5). All 61 tests in the suite pass.
- **Task 8 (2026-04-23):** Implemented `preflight.dart`, `version_bump.dart`, `collect_commits.dart`. `VersionBumpStep` and `CollectCommitsStep` each accept an optional explicit source (for tests) and otherwise construct one from `config` + `workingDirectory` at run time via a small switch on `type`. `PreflightStep` injects three test seams: `runProcess` (for git/dart subprocess mocking), `environment` (for the env-var check), and `gitignorePrompt` (for the soft-check prompt). **Design decision on check ordering:** all hard checks run (they don't short-circuit on the first failure), then the step throws with a summary listing every failed check — more useful than fail-on-first because the user sees the full list of issues per run. The `.shipnotes/` gitignore soft check runs **last and only if all hard checks passed**; there's no point prompting the user when the release is about to abort anyway. Tests: 3 version_bump (min 3), 4 collect_commits (min 4), 9 preflight (min 8). All 77 tests in the suite pass.
- **Task 9 (2026-04-23):** Implemented `generate_notes.dart` and `human_review.dart`. `GenerateNotesStep` has three injectable dependencies (`llmProvider`, `outputFormatter`, `promptTemplate`) — tests inject all three; the CLI lets all three default (provider → `AnthropicProvider(client: http.Client())`, formatter → `PlayStoreFormatter`, template → `loadFromAsset`). Per Task 0 answer 6, `localeNames` is a small static map at the top of the file; unknown locale codes throw with a clear add-to-map message. JSON response parsing defensively strips ```json fences via regex before `jsonDecode`. `inputsFor` includes the commit SHA list so the step re-runs when commits change. **HumanReviewStep design decision:** `inputsFor` returns a fresh nonce (microseconds timestamp) so the pipeline's skip-on-hash-match mechanism never skips the human pause — the user must confirm every release, even on re-runs. `--skip-confirmation` branches early and records `skipped: true` in the output. `"yes"` (case-insensitive, trimmed) is the only accepted confirmation; anything else (including null/EOF) throws `HumanReviewAborted`. Tests: 6 generate_notes (min 5), 6 human_review (min 3). All 89 tests in the suite pass.
- **Task 10 (2026-04-23):** Implemented `commit_and_tag.dart`, `build.dart`, `upload.dart`, `summarize.dart`. `CommitAndTagStep` and `BuildStep` both take an injectable `ProcessRunner` (the typedef now lives in `preflight.dart` — other step files import it from there). Build output/stderr are buffered (not streamed) — the plan said "streams output to logger" but `Process.run`'s buffered approach is simpler for V1 and the test coverage doesn't distinguish. `UploadStep` is a pure stub with two branches (disabled vs enabled-but-not-implemented), both of which succeed and flag `manual_action_required: true`. **SummarizeStep deviation from plan:** the plan says "Always runs, even if a prior step failed". The current `Pipeline` stops on first failure so SummarizeStep as a regular pipeline step doesn't run after a failure. Noted in the step's doc comment and flagged for Task 11: the CLI layer can invoke `SummarizeStep.run` directly from a `catch` block to satisfy the "always runs" semantic without changing Pipeline's fail-fast contract. Tests: 4 commit_and_tag (min 3), 4 build (min 3), 2 upload (min 2), 2 summarize (min 2). All 101 tests in the suite pass.
- **Task 11 (2026-04-23):** Implemented `bin/shipnotes.dart`, `lib/shipnotes.dart`, and `test/integration/full_pipeline_test.dart`. **Library exports:** `lib/shipnotes.dart` re-exports exactly the classes the plan listed — `ShipnotesConfig` and its nested config classes, `Pipeline` + `PipelineResult`, `Logger` + `LogLevel`, and the four extension-seam interfaces (`LLMProvider`, `CommitSource`, `VersionSource`, `OutputFormatter`) — plus the two associated domain classes (`Commit`, `VersionBump`). Nothing else from `lib/src/` is re-exported. `bin/shipnotes.dart` imports step implementations directly from `src/` since they're not part of the public surface. **CLI:** uses `package:args`, supports every flag/option from the plan (`--version-bump`, `--force`, `--force-step`, `--verbose`, `--dry-run`, `--skip-confirmation`, `--help`). Resolves `workingDirectory` as the absolute parent of the config path. Catches exceptions, logs them, exits 1 — clean exit 0 on success. **Integration test:** sets up a fixture repo + a bare local origin (so `git push --follow-tags` works), seeds 7 commits (1 initial + 6 varied), injects a `_MockLLMProvider` and a `fakeBuildRunner` that writes the AAB file. **Deviation from Task 0 answer 7:** the answer preferred the fixture's `shipnotes.yaml` to drive the build via a benign config command like `touch ...`, but `touch` isn't cross-platform. Instead the test injects a `runProcess` into `BuildStep` that creates the artifact file directly. The spirit is preserved — the real `Pipeline`, `BuildStep`, and other classes run; only the leaf subprocess is faked. All plan assertions pass: version bumped in pubspec, locale files written with expected content, release commit + annotated tag created, artifact exists, all 9 state files (`01_preflight.json` through `09_summarize.json`) written. All 102 tests in the suite pass — **V1 is done**.
- **Pre-V1 fix (2026-05-09):** First Windows dry-run against the Cuando repo crashed in preflight at `flutter test` with `ProcessException: The system cannot find the file specified`. Root cause: Dart's `Process.run` does not consult `PATHEXT` on Windows (https://github.com/dart-lang/sdk/issues/37751), so a bare name like `flutter` resolves to the Unix shell script (`flutter`) instead of `flutter.bat`. Two of nine pipeline steps (preflight `flutter test`, build `flutter build appbundle --release`) were broken on Windows. Introduced `lib/src/util/run_process.dart` with a `runProcess` helper that sets `runInShell: Platform.isWindows` (delegating to `cmd.exe`, which honors PATHEXT) and a `ProcessRunner` typedef (moved here from `preflight.dart`; the old location now re-exports). Refactored `preflight.dart`, `commit_and_tag.dart`, `build.dart`, `git_commit_source.dart`, and `human_review.dart` (editor invocation) to route through the helper — the existing `runProcess` constructor seam on each step is preserved so the integration test's BuildStep injection still works. Added a test seam (`debugSetProcessRunImpl`) and 5 unit tests in `test/util/run_process_test.dart` that lock in the `runInShell == Platform.isWindows` contract via inspection without spawning real processes (one test does spawn `git --version` to verify the seam restores cleanly). All 107 tests pass; `dart analyze` and `dart format` clean.
- **Pre-V1 polish (2026-05-08):** Renamed the credential env var from the generic `ANTHROPIC_API_KEY` to the tool-scoped `SHIPNOTES_ANTHROPIC_KEY` after a Cuando dry-run surfaced the silent-collision risk (any other tool reading the conventional name would grab the same key). No backward-compatibility fallback — V1 hadn't shipped, so no users to deprecate. Source updates in `anthropic_provider.dart` and `preflight.dart`; the missing-key error message is now multi-line with cmd / PowerShell / Unix `set`/`export` syntax and a link to `console.anthropic.com/settings/keys`, factored into a shared `missingKeyMessage` const exported from `anthropic_provider.dart`. Both call sites carry a comment block flagging where future credential-source resolution (OS keychain, credential helpers) would slot in. Added a Configuration section to `README.md`. Updated `IMPLEMENTATION_PLAN.md`, `DESIGN.md`, `.env.example`, and tests (`preflight_test.dart`, `full_pipeline_test.dart`). All 102 tests still pass; `dart analyze` and `dart format` clean.

## Pre-V1 polish — Per-step timing and live subprocess output

**Status:** Done (2026-05-11).

### Implementation notes (2026-05-11)

Followed the recon plan as confirmed. Both judgment-call decisions applied: `stepEnd` fires on the skip path (via a separate `Logger.stepSkipped(name)` method that prints `<== {name} skipped` rather than `(0.0s)` per the user's "skipped reads cleaner" preference); `runProcess` got an optional `Logger? logger` named param that logs captured stdout AND stderr at debug level when non-empty.

**Logger.** Added `stepEnd(name, Duration)` and `stepSkipped(name)`, both always-shown like `step()`, both dim-colored so completed steps don't compete visually with the active `==>` header above them. Duration formatted as one decimal (`(1.3s)`).

**Pipeline.** Captures `start = DateTime.now()` immediately before each step's read/run. Emits `stepEnd(name, elapsed)` after a successful run; emits `stepSkipped(name)` on the skip path. State persistence happens between `step.run()` and `stepEnd` (so the marker reflects total wall-clock including the state write — appropriate, since both are work the pipeline does).

**`runProcess` / `runProcessStreaming`.** Both live in `lib/src/util/run_process.dart`. Same signature shape; `runProcess` uses the existing `_runImpl` seam (`debugSetProcessRunImpl`), `runProcessStreaming` uses a new `_startImpl` seam (`debugSetProcessStartImpl`). Streaming pipes bytes to live IO sinks (default `stdout`/`stderr`) while concurrently buffering into `BytesBuilder`s; once `exitCode` resolves and both stream-listeners finish, the buffered bytes are decoded and packed into a `ProcessResult` with the real `process.pid`.

**One additive deviation from the plan worth flagging.** `runProcessStreaming` took an extra pair of named params — `IOSink? liveStdout, IOSink? liveStderr` — that default to `stdout`/`stderr`. The plan literally said "pipes stdout/stderr through to the parent process's stdout/stderr." That's still the production behavior; the params exist so the streaming unit tests can pass a `_NullSink` to suppress live output that would otherwise pollute the test runner's log. Production callers don't pass them. Pragmatic test-friendliness; no production-surface change.

**`logger` on `runProcessStreaming`.** Accepted for signature symmetry with `runProcess` but intentionally unused (output is already going live to the parent — a debug log would duplicate). Doc-commented on the function.

**ProcessRunner typedef stayed narrow.** Did *not* expand it to include `Logger? logger`. Reason: expanding would cascade into ~10 test fakes (closures + named functions) all needing extra optional params. Instead, each step refactored its internal pattern: stores the injected runner as `_runProcessOverride` (nullable); calls go through a small per-step `_run(StepContext, ...)` dispatcher that uses the override if set, else routes through `proc.runProcess(... logger: ctx.logger)` (or `proc.runProcessStreaming(...)`) directly. Net effect: production gets centralized verbose logging via the helper's `logger` param; tests stay unchanged. PreflightStep additionally took a second optional `runProcessStreaming` constructor param that falls back to `runProcess` if only the silent seam was injected — so existing PreflightStep tests work without modification.

**GitCommitSource.** Threaded an optional `Logger? logger` through the constructor and passes it to `runProcess` so `--verbose` covers git_commit_source too. `CollectCommitsStep` now passes `context.logger`.

**Two streaming call sites only.** `PreflightStep._checkTests` and `BuildStep` are the only sites switched to streaming. All other subprocess sites (preflight's git/dart/dart analyze/dart format, commit_and_tag's git, git_commit_source's git) still use `runProcess` (silent + optional debug-logging when logger is passed).

**BuildStep cleanup.** Dropped its previous local `context.logger.debug(r.stdout)` (lines 70–72 of the prior version). The new streaming path emits live output; the silent-test-injection path doesn't need verbose logging. Behavior change for tests using the constructor-injected silent runner: they no longer get verbose stdout logging, which is fine because tests run at `LogLevel.error` anyway.

**Tests.**

- `test/util/run_process_streaming_test.dart` (new, 5 tests): runInShell forwarded; exit code propagated; canned stdout/stderr captured into the result; **256 KiB no-deadlock test** (spawns a real `dart run <tempscript>` that emits 256 KiB to stdout; passes within seconds, would hang indefinitely without concurrent drain); executable/args/cwd forwarded.
- `test/pipeline_test.dart` (extended, +2 tests): `==> sample` + matching `<== sample (\d+\.\d+s)` end marker; `<== idempotent skipped` appears on the skip path and does NOT carry a `(Xs)` suffix.

All 114 tests pass (107 prior + 5 streaming + 2 pipeline markers). `dart analyze` clean. `dart format` clean.

### Recon (2026-05-10)

Surveyed the existing pieces the plan touches. Findings below; nothing blocks implementation, but two small judgment calls deserve a sign-off before I write code.

**1. Logger.** `Logger.step(name)` (in `lib/src/logger.dart` line 69) prints a blank line spacer then `==> {name}` in bold cyan, always, ignoring level. No existing peer for end-of-step. Proposed addition:

```dart
/// Prints a step-end marker with elapsed time. Always shown. Mirrors
/// [step] visually so opens/closes pair clearly in the log.
void stepEnd(String name, Duration elapsed) {
  final secs = (elapsed.inMilliseconds / 1000).toStringAsFixed(1);
  _sink.writeln(_color('<== $name (${secs}s)', _dim));
}
```

The dim color (already defined in the class) gives less visual weight than the opening `==>` marker, so a series of completed steps doesn't compete with the active step header. Format `(Xs)` with one decimal matches the plan's spec literally.

**2. Pipeline.** `Logger.step()` is called once at `pipeline.dart` line 40, immediately before each step runs (or is skipped). The plan's claim is correct — no Step/StepBase change needed; capture `start` before the read/run, emit `stepEnd` after. One small judgment call: the skip branch (existing state matches) currently logs `"Skipping (inputs unchanged since last run)."` and then `continue`s. I plan to call `stepEnd` on the skip path too, since the plan says "timing visible on every step" and skipped steps still consumed wall-clock time (state read + hash compute). Skip-path elapsed will be tiny but present and will document that the skip happened. Flag if you'd rather suppress on skip.

**3. `runProcess`.** Current shape (in `lib/src/util/run_process.dart`):

```dart
Future<ProcessResult> runProcess(
  String executable,
  List<String> arguments, {
  String? workingDirectory,
  Encoding? stdoutEncoding,
  Encoding? stderrEncoding,
});  // applies runInShell: Platform.isWindows internally
```

`ProcessResult` is a sealed value class with `pid`, `exitCode`, `stdout`, `stderr` — fine to return directly from the streaming helper too (no need for a separate record type). Mirroring concretely: same name suffix `runProcessStreaming`, same positional + named args, same `runInShell: Platform.isWindows` decision applied internally. Different impl: uses `Process.start`, pipes `process.stdout` and `process.stderr` to `stdout`/`stderr` in real time via `Stream.listen` while concurrently appending to in-memory `BytesBuilder`s, then constructs and returns a `ProcessResult` from the captured bytes once the process exits. This makes the on-failure error message (in `BuildStep`) still able to include stdout/stderr. The encoding params apply to the captured copies; the live passthrough writes raw bytes to the parent's stdout/stderr (terminal handles its own decoding).

**Verbose-mode centralization.** Currently `BuildStep` (lines 70–72) is the only silent-capture call site that logs stdout at debug level. The plan asks to centralize. The cleanest centralization is to add an optional `Logger? logger` parameter to `runProcess` — when provided, log captured stdout at debug after the call returns. This means every silent-capture call site (preflight's git/dart calls, commit_and_tag's git calls, git_commit_source) gets `--verbose` stdout logging for free, and `BuildStep` stops doing it itself. Flag if you'd rather keep the helper logger-agnostic and instead introduce a tiny `runProcessLogged(logger, ...)` wrapper.

**4. Two streaming call sites.**

- `PreflightStep._checkTests` (`preflight.dart` lines 174–192): uses `_runProcess` (the constructor-injected `ProcessRunner`, defaults to `runProcess`). No wrapping logic beyond exit-code check and a `_CheckFailed` throw. Swap is clean.
- `BuildStep.run` (`build.dart` line 58): uses `_runProcess` (same pattern, defaults to `runProcess`). Wrapping: exit-code check + on-failure error includes stdout/stderr (must keep), the debug-log of stdout at lines 70–72 (will move to the helper per centralization above), artifact-existence check after. Swap is clean if the streaming helper returns a `ProcessResult` with captured stdout/stderr — which the design above does.

The integration test's `BuildStep(runProcess: fakeBuildRunner)` injection still works: the typedef stays, the test's fake returns a `ProcessResult` directly, no streaming involved. The default switches from `runProcess` to `runProcessStreaming`. Same for `PreflightStep`.

**5. Test seam.** Yes — `debugSetProcessRunImpl` (run_process.dart line 50) installs a fake `ProcessRunImpl` (signature includes `runInShell` so tests can assert it). For streaming, I'll add an analogous seam: a `ProcessStartImpl` typedef matching `Process.start`'s essentials (executable, args, workingDirectory, runInShell — Process.start returns `Future<Process>`), and `debugSetProcessStartImpl(impl)` to install a fake. The `runInShell == Platform.isWindows` test then installs a fake Process.start, calls `runProcessStreaming`, and asserts the observed `runInShell` value — same pattern as the existing test on line 11 of `run_process_test.dart`.

**6. Pipe-buffer / no-deadlock test plan.** Linux pipe buffer is typically 64 KiB; Windows is variable (~4–8 KiB). The deadlock to guard against: subprocess emits more than the buffer holds → blocks on write waiting for reader. If `runProcessStreaming` awaits `process.exitCode` *before* draining stdout, the process never exits, and the await never returns. The streaming helper must drain concurrently.

Test plan: write a tiny temp `.dart` file with a one-liner `main` that emits ≥256 KiB to stdout and exits 0, then `runProcessStreaming('dart', ['run', tempScript.path])`. `dart` is guaranteed to be on PATH wherever shipnotes' tests run (test harness uses it). Assert: completes within a generous timeout (e.g. 30s), exit code 0, captured stdout length ≥ 256 KiB. Cross-platform without depending on python/bash. Tear down the temp file in `tearDown`.

The existing `runProcess` test for runInShell uses the seam (no real process). The streaming runInShell test will use the seam too. The pipe-buffer test is the one that has to actually spawn a real process.

**Open questions / judgment calls to confirm before implementation.**

- (a) Emit `stepEnd` on the skip path? *(I recommend yes — small but informative.)*
- (b) Centralize verbose-stdout logging by adding `Logger? logger` to `runProcess`? *(I recommend yes — minimal API addition, every silent-capture site benefits.)*

If both are fine as proposed, this is "no blockers, ready to implement." I'll wait for your call on (a) and (b) before touching code.

## Pre-V1 polish — Move length-limit ownership into OutputFormatter

**Status:** Done (2026-05-12).

### Implementation notes (2026-05-12)

Followed the recon plan as confirmed. No deviations beyond what the recon flagged.

**Interface and implementation.** `OutputFormatter` gained `int get maxCharsPerLocale;`. `PlayStoreFormatter` declares `int get maxCharsPerLocale => 500;` as a plain getter and uses it in `write`'s budget validation (formerly `config.maxCharsPerLocale`). Did *not* add `targetCharsPerLocale` per the explicit "lean toward wait" recon decision — the 0.85 ratio belongs in the auto-retry task that needs it.

**Config schema migration.** `OutputConfig.maxCharsPerLocale` (field, constructor param, factory line) all removed. New detection at the top of `OutputConfig._fromYaml`: if the input map contains `max_chars_per_locale`, throw `ConfigException` with the migration text confirmed in recon — names the field, names the new owner (`OutputFormatter` / `PlayStoreFormatter declares 500`), tells the user to remove the line. Fires *before* `_Section.ensureNoExtras` so users see a specific message rather than `Unknown key(s): max_chars_per_locale`.

**`GenerateNotesStep`.** Both reads (`inputsFor` line 62, `_buildValues` line 139) now source from the constructed formatter via `formatter.maxCharsPerLocale`. The formatter is constructed early in both `run` and `inputsFor` via `_explicitFormatter ?? _defaultFormatter(context)`. Constructed twice when running (once in `inputsFor` for the hash, once in `run` for the actual work) — fine because construction is cheap; alternative would be a stored field but that complicates the `_explicitFormatter` test seam without real benefit.

**Tests.**

- `test/formatters/play_store_formatter_test.dart`: removed `maxCharsPerLocale` from `makeConfig` helper; over-limit test still passes (uses `'x' * 501` against the formatter's own 500 limit). Added a new test asserting `PlayStoreFormatter().maxCharsPerLocale == 500`.
- `test/config_test.dart`: removed `max_chars_per_locale: 400` from the valid-config YAML and its assertion; removed `expect(config.output.maxCharsPerLocale, 500)` from the defaults test. Added a new test that an old config with `output.max_chars_per_locale` throws `ConfigException` with the migration message (`contains('max_chars_per_locale')`, `contains('OutputFormatter')`, `path == 'output'`).
- `test/steps/generate_notes_test.dart`: removed the field from the inline `OutputConfig` literal. Added a new `_BiggerLimitFormatter` (subclass of `PlayStoreFormatter` with `maxCharsPerLocale => 750`) and a test that asserts the rendered prompt contains `Max=750` (and `isNot(contains('Max=500'))`) — confirms the limit is sourced from the formatter, not from a stale config value.
- Fan-out: removed `maxCharsPerLocale: 500,` from every step-test `OutputConfig` literal (9 step tests + `pipeline_test.dart`).
- `test/integration/full_pipeline_test.dart`: removed `max_chars_per_locale: 500` from the inline fixture YAML.

**`example/shipnotes.yaml`.** Single line removed.

**DESIGN.md / README.md.** DESIGN.md's OutputFormatter extension-seam paragraph was already added in the earlier docs commit (`9717cef`) — accurately describes the new architecture without edits. README.md has no per-locale-limit mention; no change needed.

**Cross-repo Cuando reminder (NOT part of this commit).** The Cuando repo's own `shipnotes.yaml` still has `max_chars_per_locale: 500` and will throw the migration error on its next ship run. Remove that line in the Cuando repo before the next Cuando release. Different repo, separate manual step.

All 117 tests pass (114 prior + 3 new: formatter limit, config migration, formatter-as-source-of-limit). `dart analyze` clean. `dart format` clean.

### Recon (2026-05-12)

Surveyed all files the task touches. Nothing structurally blocks the implementation; a few small judgment calls are flagged below for sign-off.

**1. `OutputFormatter` interface** (`lib/src/formatters/output_formatter.dart`). One method today: `write(...)`. Cleanest place for `maxCharsPerLocale` is an abstract `int` getter on the interface — same shape as the plan literally calls for. Sketch:

```dart
abstract class OutputFormatter {
  int get maxCharsPerLocale;
  Future<List<File>> write({
    required Map<String, String> localeToNotes,
    required String version,
    required OutputConfig config,
  });
}
```

**On `targetCharsPerLocale`.** The plan describes it as optional (default `(maxCharsPerLocale * 0.85).round()`). The user's prompt explicitly leans toward *not* adding it now: "this commit should not depend on the auto-retry work, and adding a placeholder that nothing reads yet is loose-end-ish." Agreed. *I will not add `targetCharsPerLocale` in this commit.* The 0.85 ratio belongs in whichever layer needs it — likely the auto-retry task, which can introduce it then either as a getter on the formatter or as a value computed in `GenerateNotesStep` before rendering. Either fits; defer the decision.

**2. `PlayStoreFormatter`** (`lib/src/formatters/play_store_formatter.dart`). Currently uses `config.maxCharsPerLocale` (twice: lines 28 and 31) for budget validation. Constructor takes only `baseDirectory`. The 500 currently lives in *config defaults* (in `OutputConfig._fromYaml`, line 158: `optionalIntWithDefault('max_chars_per_locale', 500)`). After this task the 500 lives in `PlayStoreFormatter` as a getter. **I recommend a plain getter, not a static const field or constructor-injected value:** plain getter is the simplest expression of the contract ("PlayStore's limit is always 500 — it's a Google policy constant, not a configurable knob") and matches the plan's literal spec ("declares `maxCharsPerLocale => 500;` as a hard-coded constant"). If a hypothetical future test wanted to vary it, an override-via-subclass is trivial; constructor injection is over-engineered for V1.

**3. `OutputConfig`** (`lib/src/config.dart`). Currently parses `max_chars_per_locale` at line 158 via `optionalIntWithDefault(..., 500)`; carries it as `final int maxCharsPerLocale` on the class. Unknown-key rejection happens via `_Section.ensureNoExtras()` (lines 516–528) which throws `ConfigException('Unknown key(s): X', path: 'output')` — generic, no migration hint. **The plan asks for a friendly migration message.** Cleanest implementation: at the top of `OutputConfig._fromYaml`, before constructing the `_Section`, check `if (map.containsKey('max_chars_per_locale')) throw ConfigException(...)`. Proposed message:

> `The 'max_chars_per_locale' field has moved out of config — per-locale length limits are now owned by the OutputFormatter (PlayStoreFormatter declares 500). Remove this line from your shipnotes.yaml.`

This precedes generic unknown-key handling so the user sees the named, actionable hint rather than `Unknown key(s): max_chars_per_locale`. After removal, the field is gone from `OutputConfig` entirely (field, constructor param, factory line).

**4. `GenerateNotesStep`** (`lib/src/steps/generate_notes.dart`). Two reads of `config.output.maxCharsPerLocale` today:

- Line 62 in `inputsFor`: it's part of the inputs hash (so config changes invalidate cached state).
- Line 139 in `_buildValues`: the `max_chars` template value handed to the prompt.

After the change, both need to source from the constructed formatter. The smallest change: construct the formatter *before* building inputs/values, then pass `formatter.maxCharsPerLocale` into both. There's one wrinkle — `inputsFor` is called by the pipeline *before* `run`, and currently doesn't construct the formatter. I'll move the formatter resolution out of `run` into a helper that's also callable from `inputsFor`, or just inline the same resolution logic in both places. Either is fine; I'll pick whichever reads cleanest.

**5. Prompt template** (`lib/src/llm/prompts/release_notes.prompt`). Line 15: `Each locale's notes must be under {{max_chars}} characters total.` `{{max_chars}}` placeholder stays. **Not adding `{{target_chars}}`** per recon item 1 — wait for the auto-retry task.

**6. `example/shipnotes.yaml`.** Line 20: `max_chars_per_locale: 500`. Single line to remove. No other sample-config changes needed. Explicitly confirmed in the fan-out — this *is* a tracked file in the shipnotes repo and gets updated alongside the test fixtures.

**Cross-repo reminder (not part of this commit):** the Cuando repo's own `shipnotes.yaml` still carries `max_chars_per_locale: 500` and will throw a `ConfigException` (with the migration message) on the first ship run after this change lands. Remove that line in the Cuando repo before the next Cuando release. Different repo, separate manual step — flagging here so a future ship doesn't surprise with a config error.

**7. Test files to update.** More than the plan's minimum list — I'll list them all so nothing's missed.

- `test/formatters/play_store_formatter_test.dart`: `makeConfig` helper has `int maxCharsPerLocale = 500` param and passes it to `OutputConfig`. Both removed. Plus add a new test asserting `PlayStoreFormatter().maxCharsPerLocale == 500`. The over-limit-locale test (`makeConfig(maxCharsPerLocale: 500)` at line 83) — the limit no longer comes from `OutputConfig`, so the test needs to either use a formatter with a smaller limit (subclass-override pattern) or use long-enough content that hits 500. I'll do the latter — simpler than introducing a subclass just for tests.
- `test/config_test.dart`: remove `max_chars_per_locale: 400` from the valid-config YAML (line 44) and the corresponding `expect(config.output.maxCharsPerLocale, 400)` (line 79). Drop the `expect(config.output.maxCharsPerLocale, 500)` from the defaults-applied test (line 132). Add a new test asserting that a YAML with `max_chars_per_locale` set throws `ConfigException` with the migration message.
- `test/integration/full_pipeline_test.dart` (line 115): remove `max_chars_per_locale: 500` from the inline fixture YAML.
- `test/pipeline_test.dart` (line 113): remove `maxCharsPerLocale: 500` from the `_makeConfig` literal.
- `test/steps/{build,collect_commits,commit_and_tag,generate_notes,preflight,human_review,summarize,upload,version_bump}_test.dart`: each constructs an `OutputConfig` with `maxCharsPerLocale: 500`. 9 files, 1 line each. All mechanical.
- `test/steps/generate_notes_test.dart`: add a new test asserting `Max={{max_chars}}` in the rendered prompt comes from the formatter's `maxCharsPerLocale`, not from config. Easiest way: inject a `PlayStoreFormatter` subclass (anonymous if Dart allows it; otherwise a tiny test class) with `maxCharsPerLocale => 750`; assert the rendered prompt contains `Max=750`. That isolates "where the number came from."

**`OutputFormatter.write`'s `config` param.** The `config: context.config.output` is still needed for `directory`, `filenamePattern`, `formatter`, and `locales`. Only `maxCharsPerLocale` moves out. The `write` signature stays the same.

**Open question / judgment call to confirm before implementation:** the "old config throws" test message. Plan says "ConfigException with a migration message." My proposed text (in recon item 3) names the field, names the new owner (PlayStoreFormatter / OutputFormatter), and says to remove the line. Acceptable, or want different wording?

If the wording is fine, this is "no blockers, ready to implement" for the main task.

## Pre-V1 polish — Adjunct: suppress wall-clock timing on interactive steps

**Status:** Done (2026-05-12). Bundled into a separate commit per the user's instruction.

### Implementation notes (2026-05-12)

Followed the recon plan. One small structural change came up during implementation: `Step` had a default body for `inputsFor` and (after adding) for `isInteractive`, but all concrete step classes used `implements Step`. In Dart, `implements` requires explicit implementations even for members the parent declares concretely — so the new default `isInteractive => false` didn't carry through, and the analyzer flagged 8 missing implementations.

**Decision:** switched every concrete step class (and `_FakeStep` in `pipeline_test.dart`) from `implements Step` to `extends Step`. This is the natural OOP shape: `Step` is an abstract base with default behavior for non-essential members; subclasses inherit those defaults and override what they need. The alternative — adding 8 boilerplate `bool get isInteractive => false` lines — duplicates a non-decision at every site. One-word change in 10 files; constructors weren't affected (Step has no parameters); no test impact.

**`Logger.stepEndInteractive(name)`** prints `<== $name` (dim, no `(Xs)` suffix, no `skipped` verb). `Pipeline` checks `step.isInteractive` after a successful `run` and dispatches to `stepEndInteractive` instead of `stepEnd(name, duration)`. The skip path is unchanged — skip means "didn't run at all," which is orthogonal to interactivity.

**`HumanReviewStep` overrides `isInteractive => true`.** Only step in V1 that does. Future interactive steps (none planned) would override the same way.

**Tests.** New `pipeline_test.dart` case `'interactive step end marker has no duration suffix'` constructs a `_FakeStep` with `isInteractive: true`, runs it, asserts the buffered logger output contains `<== human_pause` but does NOT match `<== human_pause (\d` (the duration pattern). Existing `_FakeStep` constructor took an `isInteractive` named param with default false; no impact on existing tests.

All 118 tests pass (117 from main commit + 1 interactive marker test). `dart analyze` clean. `dart format` clean.

### Recon — adjunct: human-review timing (2026-05-12)

Smaller, separate. Plan from the user prompt:

- Add `bool get isInteractive => false;` to `Step` (base, in `lib/src/steps/step.dart`).
- Override to `true` in `HumanReviewStep`.
- In `Pipeline`, when `step.isInteractive`, skip the duration — emit just `<== {step_name}` (no `(Xs)`).
- New `pipeline_test.dart` case: interactive step's end marker has no duration substring.

**Logger surface.** Two options: (a) add a new method `Logger.stepEndInteractive(name)` (no duration); (b) overload — make `stepEnd`'s duration nullable and treat null as "interactive, no duration." Going with (a) — it reads better at the call site (`logger.stepEndInteractive(step.name)` is self-documenting) and keeps the existing `stepEnd(name, elapsed)` signature unchanged. I'll print `<== $name` plain (no `(Xs)`, no `skipped` verb) since neither verb applies — the human took as long as they took, it's not skipped.

No blockers on the adjunct either.

### Commits

Two commits as instructed:

1. `refactor: move length-limit ownership into OutputFormatter` (main task; exact message per plan).
2. `fix: suppress wall-clock timing on interactive steps` (adjunct).

Order: I'll commit the OutputFormatter refactor first (the larger diff with the test fan-out), then the timing adjunct (small, mostly Pipeline + Logger + one test). They don't depend on each other; this order keeps each diff focused.

Stopping here. Awaiting confirmation on the migration message wording (or any other adjustments to the recon plan) before implementing.

## Pre-V1 polish — Parting message with cleanup recipe on abort or dry-run

**Status:** Done (2026-05-12).

### Implementation notes (2026-05-12)

New module `lib/src/cleanup_recipe.dart` exposes `PartingMessage` (data class with `exitContext`, `artifacts`, `cleanupCommands`, and a `render()` method) and `buildPartingMessage({workingDirectory, exitContext})` which inspects `.shipnotes/state/` files and assembles the structured message. State files are the source of truth for which steps ran — pure JSON read, no pipeline coupling.

**Artifact detection:**

- `02_version_bump.json` exists → pubspec.yaml was bumped → add `'pubspec.yaml (bumped X → Y)'` artifact, `'git checkout -- pubspec.yaml'` cleanup line.
- `04_generate_notes.json` exists with `files_written` → release notes were written → add per-file relative paths as artifacts, `'rm -rf release_notes/v{new_version}'` cleanup line. The cleanup target is derived from the **first file's parent directory**, not from config — keeps the helper independent of config structure and (critically) ensures the recipe never accidentally matches an unrelated `release_notes/v{old_version}/` from a prior real ship.
- `06_commit_and_tag.json` exists with `dry_run: false` → real commit happened → artifacts are in git, suppress them from both the artifact list and the cleanup recipe. The exit context still renders so the user knows why the pipeline stopped (e.g., build failed after a real commit), but there's nothing to clean up.

**State files (`rm -rf .shipnotes/state/`)** are added to the cleanup recipe only when there are leftover file artifacts. If preflight failed before step 2, no state file for step 2 means no pubspec to revert, no recipe lines, no parting message (caller gets `hasArtifacts == false` and suppresses output).

**Path normalization:** the `rm -rf` target uses forward slashes regardless of platform (`relativeDir.replaceAll(r'\', '/')`), so the recipe is copy-pasteable across cmd, PowerShell, and Unix shells. Matches the existing forward-slash convention elsewhere in the docs.

**Wiring in `bin/shipnotes.dart`:**

- After successful `pipeline.run`, if `options.dryRun` is true, call `_printParting` with context `'Dry run complete. No commits made.'`. Real ships skip the message entirely.
- In the catch block (after `logger.error('$e')`), call `_printParting` with context `'Pipeline aborted: $e'`.
- `_printParting` is a 5-line helper that builds the message and prints via `logger.info` only when `hasArtifacts` is true — avoids a noise-print after preflight failures with no leftovers.

**Tests.** `test/cleanup_recipe_test.dart`, 7 cases (min was 4):

1. No state directory → empty message.
2. Version-bump-only → pubspec in artifacts + recipe, no release_notes lines.
3. Version-bump + generate-notes → both artifacts, paths relative to working dir, recipe targets the version-specific subdirectory.
4. **Prior-release-directory safety**: a `release_notes/v0.1.0+1/` exists on disk from a previous ship; the current run wrote `v0.1.2+3/`; assert the cleanup recipe targets v0.1.2+3 only and never `release_notes/` wholesale.
5. Real commit_and_tag (dry_run: false) → artifacts are committed; helper suppresses them from the recipe.
6. Dry-run commit_and_tag (dry_run: true) → artifacts still surfaced for cleanup.
7. Rendered output shape — verifies the multi-line layout (exit context, "Files written but not committed:", "To resume:", "To discard and start fresh:").

**Skipped: the spec-mentioned integration assertion.** The existing integration test calls `pipeline.run` directly (not the bin's `main`), so the parting-message wiring in `bin/shipnotes.dart` isn't exercised by that path. Adding a process-spawning integration test for cosmetic stdout would be heavy for the value — the helper has full unit coverage, and the bin wiring is 5 lines of glue. Flag-worthy if it becomes a real concern.

All 134 tests pass (127 prior + 7 new). `dart analyze` clean. `dart format` clean.

## Pre-V1 polish — Robust per-locale length validation

**Status:** Done (2026-05-12).

### Implementation notes (2026-05-12)

Followed the recon plan as confirmed. No behavioral deviations from the recon decisions. One structural adjustment surfaced during analyze (same pattern as the previous task): `PlayStoreFormatter implements OutputFormatter` didn't carry through the new default `targetCharsPerLocale` getter; switched to `extends OutputFormatter` — single-word change in one file.

**Prompt template.** `release_notes.prompt` now has both `{{target_chars}}` and `{{max_chars}}` placeholders. Added a length-budget section with target-vs-max framing ("Aim for {{target_chars}}; never exceed {{max_chars}}"), Romance-language verbosity guidance (15-25% longer than English; compress aggressively in fr/es/it/pt/ca), and a compression-techniques bullet list (combine related items; drop info-free adjectives; verbs over noun phrases).

**OutputFormatter / PlayStoreFormatter.** `OutputFormatter` gained an abstract `maxCharsPerLocale` (was already there) plus a concrete `int get targetCharsPerLocale => (maxCharsPerLocale * 0.85).round();` default with a doc comment capturing the rationale (target is headroom; max is the contract). `write` got an `allowOverLimit` named param (default false). `PlayStoreFormatter` inherits the default target (425 = 85% of 500), guards its existing throw behind `if (!allowOverLimit)`. `extends OutputFormatter` instead of `implements`.

**StepOptions.** New `allowOverLimit` field (default false), wired through `bin/shipnotes.dart` via a new `--allow-over-limit` flag.

**`GenerateNotesStep`.** Retry loop after the initial LLM call: `_maxRetries = 2` (1 initial + 2 retries = 3 total LLM calls per the locked-in math). Each retry constructs an inline retry prompt (`_buildRetryPrompt`) naming the over-limit locales and their actual/max counts, asks for shortened versions of ONLY those locales, and merges them into the running result map. Locales already within budget stay untouched. If retries don't converge, the step still writes files via `formatter.write(allowOverLimit: true)` — the hard safety check moves up to `HumanReviewStep`. New output keys: `max_chars_per_locale` (int, for HumanReview's re-check) and `over_limit_locales` (list of `{locale, actual, max}` maps). Retries log at info level: `'  Retry 1/2: shortening fr (612 > 500)'`. Final over-limit state logs at warn level.

**`HumanReviewStep`.** Reads `over_limit_locales` and `max_chars_per_locale` from `generate_notes` output. If non-empty over-limit list, surfaces a `logger.warn` line before the editor prompt: `'Locales over length limit: fr (612/500), ca (528/500). Edit before continuing.'` After the user confirms "yes" (or in the `--skip-confirmation` branch), `_enforceLengthBudget` re-reads each on-disk file and counts characters. If any are still over and `--allow-over-limit` is false, throws `HumanReviewAborted` with a message naming the offending locales and pointing at the override flag. If `--allow-over-limit` is set, logs a warn and proceeds. This honors user edits made via `$EDITOR` between the warning and the confirmation.

**Mock infrastructure.** Both `_MockLLMProvider` implementations (in `generate_notes_test.dart` and `full_pipeline_test.dart`) gained a `.sequenced(List<String>)` named constructor that returns successive responses on successive `complete` calls and falls back to the last response if the list runs out. The `generate_notes_test.dart` mock additionally records all captured prompts (not just the latest) so retry-prompt content can be asserted. Existing test call sites untouched.

**Tests.**

- `test/steps/generate_notes_test.dart`: 4 new cases — first-attempt-within-budget (no retry, no over_limit_locales); one-locale-over-limit retry converges on the second attempt (verifies retry prompt names the locale + actual + max, callCount == 2, final fr.txt is the shortened version); all-3-attempts-fail soft fall-through (verifies callCount == 3, over_limit_locales populated, files still written); `target_chars` rendered alongside `max_chars` (verifies the 0.85 default → 425 for max=500).
- `test/steps/human_review_test.dart`: 5 new cases — over_limit_locales surfaced as warning before the editor prompt; aborts after confirmation if the on-disk file is still over (error message names the limit and `--allow-over-limit`); `--allow-over-limit` bypasses the post-confirmation check; user-edits-to-within-budget pass (file shorter than limit even though `over_limit_locales` was non-empty from generate-notes); `--skip-confirmation` still enforces the budget against on-disk files (CI/automated runs don't silently ship over-limit content).
- `test/integration/full_pipeline_test.dart`: extended the existing fixture with sequenced LLM responses — first response has `es` at 600 chars (over the 500 limit), retry returns a within-budget `es`. New assertions: `mockProvider.callCount == 2`, `over_limit_locales` is empty after retries converge, final `es.txt` is the retry's content and ≤ 500 chars. Same pipeline asserts the V1 acceptance contract still passes.

**Cross-repo (Cuando).** No `shipnotes.yaml` changes needed — `--allow-over-limit` is CLI-only.

All 127 tests pass (118 prior + 4 new generate_notes + 5 new human_review). `dart analyze` clean. `dart format` clean.

### Recon (2026-05-12)

Surveyed every piece. Findings below. A couple of small judgment calls listed at the end; otherwise no blockers.

**1. LLM response flow in `GenerateNotesStep`.** `LLMProvider.complete` returns a raw `String`. `generate_notes.dart` line 97 calls `_parseJsonResponse` which strips fences, decodes JSON, validates value types, and returns `Map<String, String>` keyed by locale. The natural insertion point for the over-limit check + retry is **between `_parseJsonResponse` and `formatter.write`** (currently lines 97–100): after parse, count chars per locale, identify the over-limit set, retry up to N times if any exist, then hand the (possibly partially-shortened) map to the formatter.

**2. Prompt template structure.** `release_notes.prompt` uses `{{name}}` placeholders rendered by `PromptTemplate.render(values)`. `render` throws on any unrendered placeholder, so adding `{{target_chars}}` means I must thread that value in. I'll **add `{{target_chars}}` as a second placeholder** — the prose change is "Aim for {{target_chars}} characters; never exceed {{max_chars}}", and having two distinct numbers is exactly what the target/max framing means. Single-placeholder framing ("aim well under {{max_chars}}") would dilute the signal.

**Where does `target_chars` come from?** Per recon item from the previous task, deferred to here. I recommend **`OutputFormatter.targetCharsPerLocale` with a default of `(maxCharsPerLocale * 0.85).round()` in the interface**, so `PlayStoreFormatter` doesn't need to override unless it wants to (it doesn't — 425 is fine as the target for a 500 max). This puts the 0.85 ratio in the most architecturally honest place: it's a formatter-policy concern (e.g., a future App Store formatter with a 4000 max might want a different ratio because Apple's UI doesn't truncate as aggressively). Document the rationale in a doc comment on the getter.

**3. Retry prompt shape.** I'll inline the retry prompt **in code, not as a separate `.prompt` file.** Rationale: it's short, dynamic (the over-limit locales and counts change per attempt), and reads better at the call site than a template with three placeholders. A separate `.prompt` file would also be a second asset to deal with for the eventual AOT-compiled distribution. Sketch:

```
Your previous response had these locales over the {max_chars}-character limit:
{locales_with_counts}     # e.g., "  fr: 612 (over by 112)\n  ca: 528 (over by 28)"

Return a JSON object with shortened versions of ONLY those locales (do not
include the locales that were already within budget). The shortened versions
must be under {max_chars} characters each. Keep the same release-notes
content; just compress aggressively. Output the JSON object with no preamble
and no markdown fences.
```

The follow-up call is a fresh prompt to `LLMProvider.complete` — Anthropic's API is single-message in/out, so there's no conversational state to thread; each retry sends the full context.

**4. Formatter validation today.** `PlayStoreFormatter.write` (lines 31–39) hard-fails with `OutputFormatterException` if any locale exceeds `maxCharsPerLocale`. The plan asks: hard validation stays as the *default*, but is gated by `--allow-over-limit`. The cleanest place: add an `allowOverLimit` bool param to `OutputFormatter.write`. When true, log a warning and continue; when false, throw as today. `GenerateNotesStep` passes `context.options.allowOverLimit` through. Steps thread the override naturally; no changes to formatter constructor needed.

**5. `HumanReviewStep`.** Reads `previousOutputs['generate_notes']['files_written']` (line 63–64) — a `List<String>` of file paths. Adding `over_limit_locales` to `generate_notes`'s output is the natural channel. `HumanReviewStep` reads it (default to empty list), and if non-empty, prints a prominent warning **before** the editor prompt. Shape:

```
Generated release notes:
  release_notes/v0.1.1+2/en.txt
  release_notes/v0.1.1+2/fr.txt     # ← will list both

⚠ Locales over length limit: fr (612/500), ca (528/500). Edit before continuing.
```

Use `logger.warn` for the warning — it goes to stderr with yellow color (existing convention).

**Step outputs are the right channel.** `previousOutputs` is the existing inter-step communication mechanism; no need for shared context state. The format I'll use: `over_limit_locales: [{"locale": "fr", "actual": 612, "max": 500}, ...]` — preserves the per-locale numbers so the human-review warning can include them.

**6. `--allow-over-limit` flag wiring.** CLI flags live in `bin/shipnotes.dart` via `package:args`. Adding the flag: one `addFlag` line, one `StepOptions(allowOverLimit: ...)` field set in `main()`. `StepOptions` itself (`lib/src/steps/step.dart` line 57) needs the new field. Off by default; flows through `context.options.allowOverLimit` to `GenerateNotesStep` (which passes it to `formatter.write`) and is independent of the retry path (retries always run; the flag only affects what happens if all 3 retries still leave a locale over-limit).

**7. Logging level for retries.** `Logger.info` is correct. Existing convention: subprocess output → `debug`; user-visible step progress → `info`; soft problems → `warn`. Each retry is "we're doing something the user should know about but it's not a problem" → `info`. Sketch: `'  Retry 1/2: shortening fr (612 > 500), ca (528 > 500)'`. Match the indentation other in-step messages use (two-space prefix).

**8. LLM mock — sequenced responses.** `_MockLLMProvider` in `test/integration/full_pipeline_test.dart` (lines 28–39) currently returns a single fixed `response` regardless of how many times `complete` is called. Needs extension to support a sequence of responses — easiest path: change `_MockLLMProvider` to accept a `List<String>` of responses and pop from the front on each call. (Falls back to the last response if the list runs out, matching "retried more times than I told it to" defensively.) Same change in `test/steps/generate_notes_test.dart`'s `_MockLLMProvider` (a near-duplicate of the integration one). Both mocks are 12-line classes; adding a second constructor or a `sequenced` named factory keeps existing tests untouched.

**No new user-facing config.** `--allow-over-limit` is CLI-only. The retry count (3) is a code constant, not config — V1 won't expose it. The 0.85 target ratio is in the formatter interface, not in `shipnotes.yaml`. **Cuando's `shipnotes.yaml` does not need updating for this task.** (The pre-existing `max_chars_per_locale` cleanup from the previous task still stands.)

**Architectural shape (assembled).**

```dart
// generate_notes.dart, new flow after _parseJsonResponse:
var localeToNotes = _parseJsonResponse(response);
final overLimit = _findOverLimit(localeToNotes, formatter.maxCharsPerLocale);
final maxRetries = 2; // initial + 2 retries = 3 attempts total
for (var attempt = 1; attempt <= maxRetries && overLimit.isNotEmpty; attempt++) {
  context.logger.info('  Retry $attempt/$maxRetries: shortening ${overLimit.map(...).join(", ")}');
  final shortened = await _retryShorten(provider, context, formatter, overLimit, localeToNotes);
  localeToNotes = {...localeToNotes, ...shortened};
  overLimit = _findOverLimit(localeToNotes, formatter.maxCharsPerLocale);
}

// Soft fall-through: write files regardless; record over_limit_locales.
final files = await formatter.write(
  localeToNotes: localeToNotes,
  version: newVersion,
  config: context.config.output,
  allowOverLimit: overLimit.isNotEmpty || context.options.allowOverLimit,
);

return {
  'files_written': files.map((f) => f.path).toList(),
  'locale_count': localeToNotes.length,
  'over_limit_locales': overLimit.map((e) => {...}).toList(),
};
```

**Open questions / judgment calls before implementation:**

- (a) **`targetCharsPerLocale` lives on `OutputFormatter`** (default `(maxCharsPerLocale * 0.85).round()`)? *(I recommend yes — this is the loose end deferred from the prior task; the interface is the most honest home.)*
- (b) **Retry count: 3 total (1 initial + 2 retries)** per the plan literally. Just confirming the math — "up to 3 attempts" = initial + 2 retries, not initial + 3 retries.
- (c) **Retry prompt is inline in code, not a separate `.prompt` file**? *(I recommend yes — short, dynamic content; one fewer asset to package later.)*
- (d) **`allowOverLimit` is on `StepOptions` and threaded into `OutputFormatter.write`**? *(I recommend yes — matches the existing flag-threading pattern. Alternative: a constructor param on the formatter. The options-based design lets the same formatter instance handle either mode based on the run's intent.)*
- (e) **Wording for the warning line** — `⚠ Locales over length limit: fr (612/500), ca (528/500). Edit before continuing.` — using the warning glyph in non-color terminals could be ugly; happy to drop it (just `Locales over length limit: ...`) if you'd prefer. The `logger.warn` channel already prefixes with `warning:` and yellows the line.

If everything above looks right, this is "no blockers, ready to implement." Awaiting confirmation on (a)–(e) before touching code.

## Follow-up work

- **AOT-compiled distribution.** V1 targets `dart run` invocation only. A `dart compile exe` binary cannot read prompt files out of the source tree via `PromptTemplate.loadFromAsset`. Address when approaching V2 / pub.dev publication — likely by either (a) generating a Dart source file at build time that embeds the prompt strings, or (b) bundling the prompts directory alongside the compiled binary. Not blocking V1.
