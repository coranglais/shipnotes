# shipnotes — Implementation Plan

This document is the complete task list for building shipnotes V1. It is **immutable** — changes happen only through deliberate revisions, not through progress tracking. For current status, see `PROGRESS.md`. For architectural decisions, see `DESIGN.md`.

## How to use this plan (instructions for Claude Code)

Every CC session on this project should start by reading three files: `DESIGN.md`, `IMPLEMENTATION_PLAN.md`, and `PROGRESS.md` — in that order.

Then:

1. Check `PROGRESS.md` for the next incomplete task.
2. **Task 0 is mandatory before any code is written.** Do not skip it, even if subsequent tasks look clear. The purpose of Task 0 is to surface gaps and ambiguities *before* they cost rework.
3. For each task, follow the acceptance criteria exactly. Do not invent extra features. If something in the plan seems wrong or underspecified, stop and flag it in `PROGRESS.md` under "Open Questions" rather than silently diverging.
4. After completing a task, update `PROGRESS.md`: mark the task done, note anything worth flagging (deviations, decisions made under ambiguity, follow-up work), and identify the next incomplete task.
5. Every task ends with: `dart analyze` zero warnings, `dart format --set-exit-if-changed .` clean, `dart test` passing, and a single git commit with the message specified in the task.
6. Never commit code with failing tests or analyzer warnings. If either happens, fix before committing.

## Conventions used in this plan

- File paths are always relative to the shipnotes repo root.
- Code blocks in task specs are **signatures and shapes**, not literal copy-paste implementations. Implement the real thing based on the contract shown.
- "Tests required" lists are minimum coverage, not maximum. Add more tests if a class has behavior that could regress.
- Every task creates exactly one commit with the message listed under "Commit message."

---

## Task 0 — Plan review

**Purpose:** Read the entire plan, identify ambiguities, and confirm readiness before writing code.

**What to do:**

1. Read `DESIGN.md` end-to-end.
2. Read this plan (`IMPLEMENTATION_PLAN.md`) end-to-end.
3. In `PROGRESS.md`, under a new section titled "Task 0 Review":
   - List any parts of the plan that seem ambiguous, contradictory, or missing information you would need to implement them.
   - List any design decisions that seem questionable and explain why.
   - List any assumptions you are making that, if wrong, would significantly change your implementation.
   - Specifically address: **should `pubspec.lock` be committed?** The plan's tentative position is yes (shipnotes is primarily an executable CLI, not a library consumed by other Dart projects), but confirm this makes sense given current Dart tooling conventions and note any reason to deviate.
   - If everything else seems clear, say so explicitly — "No other open questions" is a valid answer.
4. **Stop. Do not begin Task 1.** Wait for the human to respond to your review in `PROGRESS.md` or in the next CC session's prompt.

**Acceptance:** `PROGRESS.md` has a populated "Task 0 Review" section.

**Commit message:** `Task 0 review: initial plan read-through`

---

## Task 1 — Repo scaffold

**Purpose:** Create the directory structure, config files, and empty source files so that `dart pub get` and `dart analyze` both succeed.

### Files to create

**`README.md`** — short but real. Include only the following sections in this order:

- Title (`# shipnotes`)
- One-sentence description matching the GitHub repo description.
- Status line: `**Status:** V1 in development — not yet published.`
- A `## What it does` section describing the V1 feature set in present tense (2–4 sentences, not bullet points).
- A `## Why` section (1 short paragraph) explaining the rationale — why this exists, who it's for.
- A `## Design` section (1 sentence) linking to `DESIGN.md` for technical detail.

**Do not include** (for V1): installation instructions, usage examples, features-coming-soon lists, contribution guidelines, code of conduct, badges, screenshots, acknowledgments, or a changelog summary. These belong later. A padded README for a pre-alpha tool is worse than a minimal one — it signals vaporware. The README grows as the tool grows.

**`CHANGELOG.md`** — Keep-a-Changelog style. Contents:

```markdown
# Changelog

All notable changes to shipnotes will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]
```

**`LICENSE`** — MIT. Copyright holder: `David [last name]`. If the last name is not known from context, use `David` alone — do not insert TODO placeholders in legal text.

**`pubspec.yaml`**:
- `name: shipnotes`
- `description:` matching the README's one-liner (must be 60–180 characters per pub.dev conventions even though we're not publishing yet)
- `version: 0.0.1`
- `environment:` `sdk: '>=3.5.0 <4.0.0'`
- Dependencies: `args`, `yaml`, `http`, `path`
- Dev dependencies: `test`, `lints`, `mocktail`, `build_runner`

**`analysis_options.yaml`** — include `package:lints/recommended.yaml`; under `linter.rules` enable: `always_declare_return_types`, `prefer_const_constructors`, `prefer_final_locals`, `unawaited_futures`, `avoid_print` (CLI tool uses a Logger, not print).

**`.gitignore`** — create with this exact content:

```gitignore
# Dart / Flutter
.dart_tool/
.packages
.pub-cache/
.pub/
build/

# Note: pubspec.lock IS committed for this project (CLI executable, not library).
# See DESIGN.md and Task 0 review for rationale.

# Environment and secrets
.env
.env.local
*.pem
*.key

# shipnotes' own state (in case the tool is ever run against this repo)
.shipnotes/

# Editors and IDEs
.idea/
.vscode/
*.iml
*.ipr
*.iws
*.swp
*.swo
*~

# macOS
.DS_Store
.AppleDouble
.LSOverride

# Windows
Thumbs.db
ehthumbs.db
Desktop.ini

# Linux
.fuse_hidden*
.directory
.Trash-*

# Coverage
coverage/
lcov.info

# Logs
*.log
```

**`.env.example`** — single-file content:

```
# Copy to .env and fill in your actual key.
# shipnotes reads SHIPNOTES_ANTHROPIC_KEY from the environment; .env is loaded
# automatically if present in the current working directory.
SHIPNOTES_ANTHROPIC_KEY=your_key_here
```

### Directory structure to create

Empty `.dart` files with a single doc comment stating the file's purpose. Use `.gitkeep` for directories that have no files yet.

```
bin/shipnotes.dart
lib/shipnotes.dart
lib/src/config.dart
lib/src/pipeline.dart
lib/src/state.dart
lib/src/logger.dart
lib/src/llm/llm_provider.dart
lib/src/llm/anthropic_provider.dart
lib/src/llm/prompt_template.dart
lib/src/llm/prompts/release_notes.prompt   (populated — see below)
lib/src/sources/commit_source.dart
lib/src/sources/git_commit_source.dart
lib/src/sources/version_source.dart
lib/src/sources/pubspec_version_source.dart
lib/src/formatters/output_formatter.dart
lib/src/formatters/play_store_formatter.dart
lib/src/steps/step.dart
lib/src/steps/preflight.dart
lib/src/steps/version_bump.dart
lib/src/steps/collect_commits.dart
lib/src/steps/generate_notes.dart
lib/src/steps/human_review.dart
lib/src/steps/commit_and_tag.dart
lib/src/steps/build.dart
lib/src/steps/upload.dart
lib/src/steps/summarize.dart
test/.gitkeep
example/shipnotes.yaml                     (populated — see below)
```

### `lib/src/llm/prompts/release_notes.prompt` content

```
You are generating release notes for {{app_name}}, {{app_description}}.
Audience: {{app_audience}}.

Generate release notes for version {{new_version}} based on the commits
below (changes since the previous release, {{previous_version}}).

Guidelines:
- Group changes into three sections: "New", "Improved", "Fixed".
  Omit any section with no items.
- Write for end users. No internal jargon, no implementation details.
- Each bullet point is one sentence, 8 to 15 words.
- If a commit's user-visible impact is unclear, omit it.
- If several commits describe one user-visible change, merge them.
- Keep the tone warm but not cute. Avoid marketing language.
- Each locale's notes must be under {{max_chars}} characters total.

Generate release notes in these locales: {{locales_human}}.

Translations should read naturally to native speakers, not as literal
word-for-word translations. Adjust register and idiom to each locale's
conventions for app store release notes.

Output a single JSON object keyed by locale code, with no preamble and
no markdown fences. Return JSON with keys exactly matching these locale
codes: {{locales_json}}.

Commits since {{previous_version}}:
{{commit_list}}
```

### `example/shipnotes.yaml` content

Create a complete sample config for Cuando. Include every top-level section with reasonable values. This file is used as a smoke test by config loader tests. Concrete values to use:

```yaml
# Example shipnotes config for the Cuando app.
# Drop a file like this at the root of the target project.

app:
  name: Cuando
  description: A multi-item event logger for tracking when things happen.
  audience: end users (mostly non-technical), friendly tone

version_source:
  type: pubspec
  path: pubspec.yaml

commit_source:
  type: git
  skip_prefixes: [chore, refactor, test, docs, ci, build]
  include_body: false

output:
  formatter: play_store
  max_chars_per_locale: 500
  directory: release_notes/v{version}/
  filename_pattern: "{locale}.txt"
  locales: [en, es, fr, ca, ru, cs]

llm:
  provider: anthropic
  model: claude-opus-4-7
  max_tokens: 2000

pipeline:
  require_clean_git: true
  require_main_branch: true
  run_dart_analyze: true
  run_dart_format_check: true
  run_tests: true
  run_arb_consistency_check: true
  arb_directory: lib/l10n/
  arb_template: app_en.arb

  build_command: flutter build appbundle --release
  build_output: build/app/outputs/bundle/release/app-release.aab

  upload:
    enabled: false
    # Future fields (V2):
    # service_account_key: ~/.config/play-service-account.json
    # package_name: com.cuandoapp.cuando
    # track: internal
```

### `bin/shipnotes.dart` content for Task 1

Minimal main that prints `shipnotes v0.0.1 — not yet implemented` and exits 0. Just enough that `dart run bin/shipnotes.dart` works.

### Commands to run and verify before committing

- `dart pub get` — must succeed
- `dart analyze` — must be clean
- `dart format .` — format everything
- `dart run bin/shipnotes.dart` — must print and exit 0
- `pubspec.lock` **is** committed (confirmed by Task 0 review)

**Commit message:** `Task 1: repo scaffold`

---

## Task 2 — Config loader

**Purpose:** Parse and validate `shipnotes.yaml` into strongly-typed Dart classes.

**Files to implement:** `lib/src/config.dart`.

**Contract:**

```dart
class ShipnotesConfig {
  final AppConfig app;
  final VersionSourceConfig versionSource;
  final CommitSourceConfig commitSource;
  final OutputConfig output;
  final LlmConfig llm;
  final PipelineConfig pipeline;

  static Future<ShipnotesConfig> load(String path);
}

class ConfigException implements Exception {
  final String message;
  final String? path;
  // toString should produce a clear human-readable error including path if set
}
```

Each nested config class has typed fields matching the YAML structure. No `Map<String, dynamic>` should leak out of `config.dart`.

**Requirements:**

- Use `package:yaml` to parse.
- Apply defaults at load time. Document every default in doc comments on the field.
- **Unknown keys at any nesting level** throw `ConfigException` (amended from "top-level" per Task 0 review answer 2 — strict validation everywhere).
- Required fields missing throws `ConfigException` with a message naming the missing field.
- Invalid enumerated values (e.g., `output.formatter: "foo"`) throw `ConfigException` listing valid options.
- `ConfigException`'s `path` field tracks the YAML path of the offending key (e.g., `"app"`, `"pipeline.upload"`) so error messages point at the right place.
- Strip `.env` handling from this task — that's environment, not config.

**Defaults worth documenting:**

- `llm.max_tokens`: 2000
- `llm.model`: `claude-opus-4-7`
- `pipeline.require_clean_git`: true
- `pipeline.require_main_branch`: true
- `pipeline.run_dart_analyze`: true
- `pipeline.run_dart_format_check`: true
- `pipeline.run_tests`: true
- `pipeline.run_arb_consistency_check`: true (but no-op if `arb_directory` is unset)
- `output.max_chars_per_locale`: 500
- `output.filename_pattern`: `{locale}.txt`
- `commit_source.include_body`: false
- `pipeline.upload.enabled`: false

**Tests required** (minimum 7 — `test/config_test.dart`):

1. Valid config loads with all fields populated.
2. Minimal config loads with defaults applied.
3. Required field missing throws with clear message.
4. Unknown top-level key throws.
5. Unknown nested key throws (e.g., `app.foo: bar`) — added per Task 0 review answer 2.
6. Invalid formatter type throws with message listing valid options.
7. `example/shipnotes.yaml` loads successfully (smoke test).

**Commit message:** `Task 2: config loader`

---

## Task 3 — Logger

**Purpose:** Colored, level-aware CLI output with secret redaction.

**Files to implement:** `lib/src/logger.dart`.

**Contract:**

```dart
enum LogLevel { debug, info, warn, error }

class Logger {
  Logger({this.level = LogLevel.info, IOSink? sink});

  void debug(String message);
  void info(String message);
  void warn(String message);
  void error(String message);

  // Step-aware output
  void step(String name);      // prints a section header
  void success(String message); // green checkmark
  void failure(String message); // red X

  // Redaction for structured data
  String redact(Map<String, dynamic> data);
}
```

**Requirements:**

- Use ANSI codes directly for coloring. No dependency.
- Disable colors when `stdout` is not a TTY (detect via `stdout.hasTerminal`).
- Redaction: any map key matching `RegExp(r'key|secret|token|password', caseSensitive: false)` has its value replaced with `***`.
- `debug` messages are suppressed unless `level == LogLevel.debug`.
- `warn` goes to stderr; `error` goes to stderr with non-zero-friendly formatting.

**Tests required** (minimum 4 — `test/logger_test.dart`):

1. Redaction replaces values for matching keys and leaves others intact.
2. Log level filtering: `debug` calls at `info` level produce no output.
3. Colors disabled when sink is not a TTY (test by passing a non-TTY sink).
4. `step()` output includes the section name and is visually distinct.

**Commit message:** `Task 3: logger with redaction`

---

## Task 4 — Commit and version sources

**Purpose:** Implement the "what changed and from where" half of the pipeline.

**Files to implement:**
- `lib/src/sources/commit_source.dart` (interface)
- `lib/src/sources/git_commit_source.dart` (implementation)
- `lib/src/sources/version_source.dart` (interface)
- `lib/src/sources/pubspec_version_source.dart` (implementation)

**CommitSource contract:**

```dart
abstract class CommitSource {
  Future<List<Commit>> commitsSince(String? ref);
  Future<String?> lastReleaseTag({String pattern = r'^v\d+\.\d+\.\d+$'});
}

class Commit {
  final String sha;
  final String subject;
  final String? body;
  final DateTime date;

  /// Conventional commit type parsed from subject prefix (e.g., "feat", "fix").
  /// Returns null if no recognized prefix.
  String? get type;
}
```

**GitCommitSource requirements:**

- Shell out to `git` via the shared `runProcess` helper in `lib/src/util/run_process.dart` (a thin wrapper over `Process.run` that sets `runInShell: Platform.isWindows`, so PATH-resolved executables like `flutter.bat` resolve correctly on Windows). Do not pull in a git library.
- Use a format string with `%x00` (null byte) as field separator and a unique record separator to safely handle arbitrary commit subjects.
- `commitsSince(null)` returns all commits (for first-release case).
- `commitsSince("v1.0.0")` runs `git log v1.0.0..HEAD` with the format string.
- `lastReleaseTag(pattern)` runs `git tag --list --sort=-version:refname`, filters by regex, returns the first match or null.
- `skip_prefixes` filtering is applied **at the call site**, not in the source. The source returns all commits.

**VersionSource contract:**

```dart
enum VersionBump { major, minor, patch }

abstract class VersionSource {
  Future<String> currentVersion();
  Future<void> writeVersion(String newVersion);
  Future<String> bumpVersion(VersionBump bump);
}
```

**PubspecVersionSource requirements:**

- Parses `version: X.Y.Z+BUILD` from `pubspec.yaml`.
- Build number is optional in input. **Output preserves input shape**: if the input has a build number it is incremented by 1; if the input has no build number the output also has no build number. (Per Task 0 review answer 3 — `1.2.3` → `1.2.4`, `1.2.3+5` → `1.2.4+6`.)
- `patch` bump: `1.2.3+45` → `1.2.4+46`.
- `minor` bump: `1.2.3+45` → `1.3.0+46`.
- `major` bump: `1.2.3+45` → `2.0.0+46`.
- `writeVersion` uses **regex replace** to change only the version line. Do not round-trip the YAML — that destroys comments and formatting.

**Tests required:**

- `test/sources/git_commit_source_test.dart` (minimum 5): set up a temp git repo in `setUp`, tear down in `tearDown`. Cover: commits since ref, commits since null (all), last tag with matches, last tag with no matches, subject containing special characters round-trips correctly.
- `test/sources/pubspec_version_source_test.dart` (minimum 5): patch, minor, major bumps from a seeded version; `writeVersion` preserves surrounding content; version with no build number still bumps correctly.

**Commit message:** `Task 4: commit and version sources`

---

## Task 5 — LLM provider and prompt template

**Purpose:** The brain of the tool. Load prompt templates, call the Anthropic API, parse JSON responses robustly.

**Files to implement:**
- `lib/src/llm/prompt_template.dart`
- `lib/src/llm/llm_provider.dart` (interface)
- `lib/src/llm/anthropic_provider.dart` (implementation)

**PromptTemplate contract:**

```dart
class PromptTemplate {
  PromptTemplate(this.raw);

  final String raw;

  /// Interpolates {{variable}} placeholders. Throws if any variable in the
  /// template has no corresponding value in `values`.
  String render(Map<String, String> values);

  static Future<PromptTemplate> loadFromAsset(String packageRelativePath);
}
```

**Requirements:**

- `{{variable}}` syntax. Variable names match `[a-zA-Z_][a-zA-Z0-9_]*`.
- Unknown variables left in the template after render cause an exception — fail loud, don't ship a prompt with `{{unfilled}}` in it.
- Extra variables in `values` that aren't in the template are silently ignored (allows call-site over-provisioning).
- `loadFromAsset` resolves paths relative to the shipnotes package root. For V1, this means reading from `lib/src/llm/prompts/` using `package:path` to resolve correctly whether the tool is invoked via `dart run` or from a compiled binary.

**LLMProvider contract:**

```dart
abstract class LLMProvider {
  /// Send a single user message and return the full text response.
  Future<String> complete({
    required String prompt,
    required int maxTokens,
    String? model,
  });
}
```

**AnthropicProvider requirements:**

- Use `package:http` directly. No SDK.
- Endpoint: `https://api.anthropic.com/v1/messages`.
- Headers: `x-api-key`, `anthropic-version: 2023-06-01`, `content-type: application/json`.
- Request body: `{"model": ..., "max_tokens": ..., "messages": [{"role": "user", "content": prompt}]}`.
- Response: extract `content[0].text`. If response structure unexpected, throw with the raw body included in the error message.
- Constructor takes an `http.Client` so tests can inject a mock.
- API key from `SHIPNOTES_ANTHROPIC_KEY` env var — throw a clear error if unset. (Tool-scoped name; do not read the generic `ANTHROPIC_API_KEY`, which other tools may also consume.)
- No retry logic in V1. Fail fast; the pipeline's resumability handles re-runs.

**Tests required:**

- `test/llm/prompt_template_test.dart` (minimum 5): successful render with all vars, unknown variable in template throws, extra vars in values ignored, complex templates with multiple placeholders, empty template renders to empty string.
- `test/llm/anthropic_provider_test.dart` (minimum 4, using `mocktail` for http.Client): successful call returns text, non-200 response throws with status code, unexpected JSON shape throws with body, missing API key throws before any HTTP call.

**Commit message:** `Task 5: LLM provider and prompt template`

---

## Task 6 — Output formatter

**Purpose:** Take the LLM's locale-keyed JSON and write release note files.

**Files to implement:**
- `lib/src/formatters/output_formatter.dart` (interface)
- `lib/src/formatters/play_store_formatter.dart` (implementation)

**Contract:**

```dart
abstract class OutputFormatter {
  Future<List<File>> write({
    required Map<String, String> localeToNotes,
    required String version,
    required OutputConfig config,
  });
}
```

**PlayStoreFormatter requirements:**

- Creates `release_notes/v{version}/` directory (from `config.directory`, with `{version}` interpolated).
- Writes one file per locale using `config.filenamePattern` (with `{locale}` interpolated).
- Validates each locale's notes against `config.maxCharsPerLocale`. Over-limit throws with the locale name and actual/max length.
- Returns the list of `File` objects written (for downstream use).
- Uses `package:path` for cross-platform path handling.

**Tests required** (minimum 5 — `test/formatters/play_store_formatter_test.dart`):

1. Writes correct file per locale to the right directory.
2. Interpolates `{version}` in directory and `{locale}` in filename.
3. Over-limit locale throws with diagnostic.
4. Returns the list of files written.
5. Creates directory if it doesn't exist.

**Commit message:** `Task 6: output formatter`

---

## Task 7 — Pipeline orchestrator, step base, state persistence

**Purpose:** The orchestration layer. Define what a step is, run them in order, persist state for resumability.

**Files to implement:**
- `lib/src/steps/step.dart`
- `lib/src/pipeline.dart`
- `lib/src/state.dart`

**Step contract:**

```dart
abstract class Step {
  String get name;
  int get number;  // 1-9, for state file ordering

  /// Runs the step. Returns outputs to be persisted.
  Future<Map<String, dynamic>> run(StepContext context);
}

class StepContext {
  final ShipnotesConfig config;
  final Logger logger;
  final Map<String, Map<String, dynamic>> previousOutputs;  // keyed by step name
  final StepOptions options;  // force, dryRun, skipConfirmation
}
```

**State persistence requirements:**

- Directory: `.shipnotes/state/` in the target repo.
- One file per step: `{number:02d}_{name}.json`.
- File content: `{"step": name, "ran_at": ISO timestamp, "inputs_hash": string, "outputs": {...}}`.
- `inputs_hash` is a stable hash of the config + CLI args that affect this step. Used to detect "config changed, state is stale."
- On re-run: step is skipped if state file exists and hash matches; runs fresh otherwise.

**Pipeline requirements:**

```dart
class Pipeline {
  Pipeline(this.steps, this.config, this.logger);

  final List<Step> steps;
  final ShipnotesConfig config;
  final Logger logger;

  Future<PipelineResult> run(StepOptions options);
}
```

- Steps run in list order. Stops on first failure (throws from step).
- `--force` clears all state before running.
- `--force-step N` clears state for step N and later.
- Each step's outputs are passed to subsequent steps via `StepContext.previousOutputs`.
- Logs a section header via `logger.step()` before each step.

**Tests required:**

- `test/state_test.dart` (minimum 4): write/read round-trip, missing file returns null, stale hash returns null, `.shipnotes/state/` created if missing.
- `test/pipeline_test.dart` (minimum 5): pipeline with fake steps runs in order, state passed between steps, failure in step stops pipeline, --force clears state, skip behavior when state matches.

**Commit message:** `Task 7: pipeline and state`

---

## Task 8 — Steps 1-3 (Preflight, Version Bump, Collect Commits)

**Purpose:** Implement the first three pipeline steps end-to-end.

**Files to implement:**
- `lib/src/steps/preflight.dart`
- `lib/src/steps/version_bump.dart`
- `lib/src/steps/collect_commits.dart`

**PreflightStep requirements:**

- Runs each check in `config.pipeline` sequentially. A failing check aborts the step.
- Checks to implement (each gated by its config flag):
  - `require_clean_git`: `git status --porcelain` must return empty.
  - `require_main_branch`: current branch must be `main` or `master`.
  - `run_dart_analyze`: `dart analyze` must exit 0.
  - `run_dart_format_check`: `dart format --set-exit-if-changed .` must exit 0.
  - `run_tests`: `dart test` must exit 0 (or `flutter test` if `pubspec.yaml` has `flutter:` key — detect and choose).
  - `run_arb_consistency_check`: if `arb_directory` is set, check that every key in `arb_template` exists in every other `.arb` file in that directory and that placeholders match. Skip silently if `arb_directory` unset.
  - Env check: `SHIPNOTES_ANTHROPIC_KEY` must be set.
  - `.shipnotes/` gitignore check (soft): if the target repo's `.gitignore` does not contain a `.shipnotes/` entry, prompt interactively `"Add .shipnotes/ to .gitignore? [Y/n]"` and append on yes. Skipped under `--skip-confirmation`. If the user declines, log a warning and continue — this check does **not** fail preflight. Runs regardless of config flags. The "once per repo" contract is implemented by checking for the `.shipnotes/` entry before prompting. (DESIGN.md §State is authoritative on this behavior; added here per Task 0 review.)
- Each check logs its name and pass/fail status via `logger.success`/`logger.failure`.
- On overall failure, throws with a summary of which check(s) failed.
- Preflight is idempotent with one exception: on user consent, it appends `.shipnotes/` to the target repo's `.gitignore`. No outputs to persist.

**VersionBumpStep requirements:**

- Reads current version via `VersionSource`.
- Computes new version based on `options.versionBump` (defaults to `patch`).
- Writes new version via `VersionSource`.
- Outputs: `{"previous_version": "...", "new_version": "..."}`.
- Does **not** commit. Commit happens in step 6.

**CollectCommitsStep requirements:**

- Uses `CommitSource.lastReleaseTag()` to find the previous release.
- Calls `CommitSource.commitsSince(lastTag)`.
- Filters out commits whose type (from conventional commit prefix) is in `config.commit_source.skip_prefixes`.
- Outputs: `{"previous_tag": "v1.0.0" or null, "commits": [...], "count": N}`.
- Warns (but does not fail) if zero commits survive filtering.

**Tests required:**

- `test/steps/preflight_test.dart` (minimum 8): clean repo passes, dirty repo fails, wrong branch fails, analyze failure fails, missing env var fails, ARB mismatch fails with clear message, `.gitignore` prompt adds entry on yes, `.gitignore` prompt logs warning and continues on decline (and is bypassed under `--skip-confirmation`).
- `test/steps/version_bump_test.dart` (minimum 3): patch bump outputs correct versions, minor bump, major bump.
- `test/steps/collect_commits_test.dart` (minimum 4): commits since tag, commits with no prior tag, skip_prefixes filtering works, zero-commits warning.

**Commit message:** `Task 8: preflight, version bump, collect commits`

---

## Task 9 — Steps 4-5 (Generate Notes, Human Review)

**Purpose:** The LLM step and the review pause. The heart of the tool.

**Files to implement:**
- `lib/src/steps/generate_notes.dart`
- `lib/src/steps/human_review.dart`

**GenerateNotesStep requirements:**

- Loads `release_notes.prompt` via `PromptTemplate.loadFromAsset`.
- Builds interpolation values from config and previous step outputs:
  - `app_name`, `app_description`, `app_audience` from config
  - `new_version`, `previous_version` from VersionBumpStep outputs
  - `max_chars` from `config.output.max_chars_per_locale`
  - `locales_human`: comma-separated full language names (e.g., "English, Spanish, French"). Hardcoded map of ISO codes to human names — the map lives at the top of this file, not scattered.
  - `locales_json`: JSON array of ISO codes as a string
  - `commit_list`: formatted commit list (see below)
- `commit_list` format: one line per commit, `- {subject}` (or `- {type}: {subject}` if type is set). No SHAs, no dates — the LLM doesn't need them.
- Calls `LLMProvider.complete()`.
- Parses JSON response. Strips leading/trailing whitespace and any markdown fences defensively.
- On parse failure, throws with the raw response included.
- Hands the parsed `Map<String, String>` to `OutputFormatter.write()`.
- Outputs: `{"files_written": [paths], "locale_count": N}`.

**HumanReviewStep requirements:**

- Skipped if `options.skipConfirmation` is true.
- Otherwise:
  1. Logs a clear message listing the generated files with paths.
  2. If `$EDITOR` is set, offers to open it: `"Open in $EDITOR? [Y/n]"`. On yes, runs `$EDITOR {path}` for the primary locale (`en`, or the first one if `en` not in config).
  3. Prompts: `"Proceed with commit, tag, and build? Type 'yes' to continue:"`.
  4. Reads a line from stdin. Any response other than `yes` (case-insensitive, trimmed) aborts the pipeline.
- Outputs: `{"confirmed_at": ISO timestamp}`.
- If editing changed the files, that's picked up automatically by subsequent steps since they read from disk.

**Tests required:**

- `test/steps/generate_notes_test.dart` (minimum 5, using mock LLMProvider): prompt interpolation correct, JSON parse success, JSON parse failure throws with body, markdown fences stripped, files written to correct paths.
- `test/steps/human_review_test.dart` (minimum 3): skip-confirmation bypasses prompt, "yes" proceeds, anything else aborts. Stdin can be mocked by injecting a custom `Stream<List<int>>`.

**Commit message:** `Task 9: generate notes and human review`

---

## Task 10 — Steps 6-9 (Commit/Tag, Build, Upload stub, Summarize)

**Purpose:** Complete the pipeline. Steps 6-7 are mechanical; step 8 is stubbed; step 9 summarizes.

**Files to implement:**
- `lib/src/steps/commit_and_tag.dart`
- `lib/src/steps/build.dart`
- `lib/src/steps/upload.dart`
- `lib/src/steps/summarize.dart`

**CommitAndTagStep requirements:**

- Stages `pubspec.yaml` and the `release_notes/v{version}/` directory.
- Commits with message `Release v{version}` (version from VersionBumpStep outputs).
- Tags HEAD with `v{version}` (annotated tag, message `Release v{version}`).
- Pushes to origin with `--follow-tags`.
- Outputs: `{"tag": "v...", "commit_sha": "..."}`.
- If `options.dryRun`, logs what would happen and skips execution.

**BuildStep requirements:**

- Runs `config.pipeline.build_command` as a shell command (default: `flutter build appbundle --release`).
- Streams output to logger (at debug level for stdout, warn for stderr).
- Checks that `config.pipeline.build_output` exists after completion.
- Outputs: `{"artifact_path": "...", "artifact_size_bytes": N}`.
- If `options.dryRun`, logs and skips.

**UploadStep (STUB) requirements:**

- If `config.pipeline.upload.enabled` is false (default), logs a clear "upload disabled in config" message with instructions for manual upload, and the path to the AAB from the previous step.
- If enabled but not implemented in V1, logs: `"Automatic upload is not yet implemented in shipnotes V1. See https://developers.google.com/android-publisher for the Android Publisher API."` and exits the step successfully.
- Outputs: `{"uploaded": false, "manual_action_required": true}`.

**SummarizeStep requirements:**

- Prints a summary box:
  - Version released (from VersionBumpStep)
  - Tag created (from CommitAndTagStep)
  - Artifact path (from BuildStep)
  - Release notes paths (from GenerateNotesStep)
  - Any manual actions required (from UploadStep)
- Always runs, even if a prior step failed — but only summarizes steps that ran.
- No outputs to persist.

**Tests required:**

- `test/steps/commit_and_tag_test.dart` (minimum 3): successful commit and tag, dry-run skips execution, clean state after.
- `test/steps/build_test.dart` (minimum 3): successful build, missing artifact file throws, dry-run skips.
- `test/steps/upload_test.dart` (minimum 2): disabled upload logs correctly, enabled-but-stubbed logs the manual-action message.
- `test/steps/summarize_test.dart` (minimum 2): summary includes all expected fields, handles partial outputs gracefully.

**Commit message:** `Task 10: commit/tag, build, upload stub, summarize`

---

## Task 11 — CLI entry point and end-to-end integration test

**Purpose:** Wire everything up. Produce the runnable `shipnotes` CLI and the V1 acceptance test.

**Files to implement:**
- `bin/shipnotes.dart` (full implementation)
- `lib/shipnotes.dart` (public library exports)
- `test/integration/full_pipeline_test.dart`

**CLI requirements** (using `package:args`):

- Positional argument: path to `shipnotes.yaml` (defaults to `./shipnotes.yaml`).
- Flags:
  - `--version-bump=<patch|minor|major>` (default `patch`)
  - `--force` clears all state
  - `--force-step=<N>` clears state from step N onward
  - `--verbose` sets log level to debug
  - `--dry-run` skips side effects where possible
  - `--skip-confirmation` skips the human review pause (for CI or trusted automated runs)
  - `--help` prints usage
- On any uncaught exception, prints a clean error message and exits 1.
- Successful completion exits 0.

**Library exports** (`lib/shipnotes.dart`):

- Public: `ShipnotesConfig`, `Pipeline`, `Logger`, the four interfaces (LLMProvider, CommitSource, VersionSource, OutputFormatter).
- Nothing from `lib/src/` is re-exported — private is private.

**Integration test** (`test/integration/full_pipeline_test.dart`):

- Sets up a fixture Flutter repo in a temp directory with:
  - A `pubspec.yaml` with `version: 0.1.0+1`
  - A seeded git history of 5-10 commits with varied conventional commit prefixes
  - A minimal ARB directory with consistent keys across 2 locales
  - A `shipnotes.yaml` at the root
- Injects a mock `LLMProvider` returning a realistic release notes JSON.
- Mocks the `BuildStep`'s command to a no-op that touches the expected artifact file.
- Runs the full pipeline with `--skip-confirmation`.
- Asserts:
  - Version bumped correctly in pubspec.yaml
  - Release note files exist at expected paths with expected content
  - Commit created with expected message
  - Tag created
  - State files written for each step
- Cleans up the temp directory.

**This test is the V1 acceptance contract. If it passes, V1 is done.**

**Commit message:** `Task 11: CLI entry point and V1 integration test`

---

## Pre-V1 polish

Three findings from the first Windows dry-run of shipnotes against the Cuando repo. Each is a small but real gap that should land before V1 ships. The tasks are independent and may be implemented in any order; each gets its own commit.

### Task: Per-step timing and live subprocess output

**Purpose:** Make long-running steps observable. Today, `flutter test` (in preflight) and `flutter build appbundle --release` (in build) produce no output during execution, so a slow step is indistinguishable from a hang. Per-step timing is also useful for the user — and for the eventual blog post — to know where time goes.

**What to do:**

1. Add a per-step timing marker. The pipeline already logs a section header before each step via `Logger.step()`. After the step completes, log a closing line of the form `<== {step_name} ({Xs})` where `X` is wall-clock seconds, one decimal place. Shape it consistently in `Logger` so it's the same on every step. `Pipeline` is the natural place to time and emit; steps don't need to know about it.

2. Add `runProcessStreaming` to `lib/src/util/run_process.dart`, alongside the existing `runProcess`. Same `runInShell: Platform.isWindows` semantics; same encoding parameter shape. Difference: uses `Process.start` and pipes stdout/stderr through to the parent process's stdout/stderr in real time, while still capturing the full text for inclusion in error messages on non-zero exit. Returns a `ProcessResult`-shaped record so callers can keep the existing exit-code/stdout/stderr handling.

3. Apply `runProcessStreaming` to exactly two call sites for V1:
   - `PreflightStep._checkTests` (the `flutter test` / `dart test` call)
   - `BuildStep` (the configured `build_command`)

   Every other call site keeps `runProcess` (silent capture). Rationale: those calls are fast (`git status`, `git rev-parse`, `git log`, `git tag`, `dart analyze`, `dart format --set-exit-if-changed`, `git commit`, `git tag -a`, `git push`) and silent capture keeps the log clean.

4. Honor `--verbose`: at debug level, `runProcess` should also log captured stdout (it already does in `BuildStep`; centralize so every silent-capture call site behaves the same).

**Tests required:**

- New `test/util/run_process_streaming_test.dart` (minimum 4): exit-code propagation, stdout/stderr capture into the returned record, `runInShell == Platform.isWindows` (locked in via the existing test seam), large-output streaming doesn't deadlock (write more than the OS pipe buffer; the test should complete without hanging).
- `test/pipeline_test.dart`: an additional case asserting the `<== ...` end-marker appears in the logger output for a fake step.

**Acceptance:**

- Timing visible after every step.
- Live output visible during `flutter test` and `flutter build appbundle --release` on a real Windows + Cuando run.
- All existing 107 tests still pass; new helper has its own unit tests.
- `dart analyze` clean; `dart format` clean.

**Commit message:** `feat: per-step timing and live subprocess output`

### Task: Robust per-locale length validation

**Purpose:** Romance languages (French in particular) translate 15–25% longer than English; the LLM's first attempt sometimes exceeds the configured per-locale length limit, and today's behavior is a hard fail at the formatter validation step with no recovery. The user has to re-run the whole pipeline to retry. Make the LLM more reliably hit the limit, and recover gracefully when it doesn't.

**What to do:**

1. **Strengthen the prompt** (`lib/src/llm/prompts/release_notes.prompt`):
   - Frame the limit as a hard maximum with a target below it: e.g. "Aim for {{target_chars}} characters per locale; never exceed {{max_chars}}." A target gives the model headroom, the max is the contract.
   - Add explicit language-verbosity guidance: "Romance languages (French, Spanish, Italian, Portuguese, Catalan) tend to be 15–25% longer than English. Compress aggressively in those locales: use shorter synonyms, drop articles where idiomatic, prefer present tense over compound forms."
   - Add a sentence about compression techniques: combine related fixes into one bullet, drop adjectives that don't carry information, prefer verbs over noun phrases.
   - Pick a target/max ratio. Suggested: target = 0.85 × max. Document the rationale in a doc comment on the field where it lives.

2. **Auto-retry** in `GenerateNotesStep`:
   - After receiving the LLM response, validate every locale against the formatter's length limit (see the OutputFormatter ownership change below — by the time this task lands, the limit comes from the formatter, not config).
   - If any locale exceeds the limit, send a follow-up prompt naming the over-limit locales and their actual vs. allowed character counts, asking only for shortened versions of those specific locales. Merge the shortened versions back into the result map.
   - Up to 3 attempts total (initial + 2 retries). Log each retry at info level.
   - If after 3 attempts a locale is still over-limit, do **not** throw — fall through to step 3 below.

3. **Soft validation fall-through to human review:**
   - Mark the over-limit locales in the output (e.g., add a list `over_limit_locales: ["fr", "ca"]` to the step's outputs).
   - Write the files anyway, even if some locales are over-limit. The formatter's hard validation moves to a soft warning at this stage.
   - `HumanReviewStep` reads `over_limit_locales` from the prior step's outputs and surfaces them prominently in the review prompt: "Locales over length limit: fr (612/500), ca (528/500). Edit before continuing." The user can shorten manually and confirm.
   - The hard validation in the formatter remains, but only fires if the human review pass approves over-limit content — at which point the user knows what they're doing and an explicit override flag (e.g., `--allow-over-limit`) suppresses the hard check.

**Tests required:**

- `test/steps/generate_notes_test.dart`: add cases for first-attempt success (no retry), one-locale-over-limit retry that converges, all-attempts-fail soft fall-through that still writes files and populates `over_limit_locales`.
- `test/steps/human_review_test.dart`: add a case where `over_limit_locales` is non-empty and assert the prompt includes the over-limit warning text.
- Integration test: extend the existing fixture with an LLM mock that returns one over-limit locale on the first attempt and a corrected version on the second. Assert the pipeline completes successfully and the final files are within budget.

**Acceptance:**

- Prompt updated and the changes are reviewable as a diff in `release_notes.prompt`.
- Auto-retry implemented; tests cover converge / no-converge paths.
- Soft-validation path exercised in the integration test; the over-limit warning text is visible in the human-review prompt.
- All tests pass; analyze and format clean.

**Commit message:** `feat: robust per-locale length validation with auto-retry`

### Task: Move length-limit ownership into OutputFormatter

**Purpose:** The 500-character limit is a Play Store concern, not a shipnotes concern. Different destinations have radically different limits: Play Store 500 chars/locale, App Store Connect 4000, GitHub Releases effectively unlimited, custom destinations whatever the user picks. Making each formatter own its own limit is the right architecture and makes adding a new formatter (App Store, GitHub Releases, the user's MGP genealogy site, etc.) an additive change rather than a config-schema migration.

This task should land **before** the auto-retry task above, because the retry path needs the limit to come from the formatter, not from config.

**What to do:**

1. **Interface change** in `lib/src/formatters/output_formatter.dart`:
   - Add `int get maxCharsPerLocale;` to the `OutputFormatter` interface.
   - Optionally add `int get targetCharsPerLocale => (maxCharsPerLocale * 0.85).round();` as a default — used by the prompt's target framing. Allow overrides per formatter.

2. **PlayStoreFormatter** declares `maxCharsPerLocale => 500;` as a hard-coded constant. The number lives in the class, not in config.

3. **Config schema migration:**
   - Remove `output.max_chars_per_locale` from `OutputConfig`.
   - Update `example/shipnotes.yaml` and any other sample configs.
   - Update the config loader test that loads `example/shipnotes.yaml` (it should still pass — the field is gone, not relocated).
   - Update `ConfigException` rejection of unknown keys: `max_chars_per_locale` is now an unknown key under `output:`, so any user with an old config gets a clear error with a migration hint. (Detection plus a friendly message is fine; full auto-migration is overkill for V1.)

4. **GenerateNotesStep:**
   - Stop reading `config.output.maxCharsPerLocale`.
   - Read the limit from the constructed `OutputFormatter` instance via `formatter.maxCharsPerLocale`.
   - Pass `max_chars` (and `target_chars` if used) to the prompt template from there.

5. **Documentation:**
   - Update `DESIGN.md`'s OutputFormatter extension-seam bullet (handled in the same docs commit that introduces this plan section).
   - Update README's Configuration section if it mentions per-locale limits.

**Tests required:**

- `test/formatters/play_store_formatter_test.dart`: add a test asserting `maxCharsPerLocale == 500`.
- `test/config_test.dart`: update the existing tests to remove `max_chars_per_locale` from fixture configs; add a test that an old config with `output.max_chars_per_locale` set throws a `ConfigException` with a migration message.
- `test/steps/generate_notes_test.dart`: assert that the limit handed to the prompt comes from the formatter, not from config.

**Acceptance:**

- Config schema migration is documented (in DESIGN.md and the relevant commit message).
- `PlayStoreFormatter` declares its own limit.
- No behavior change for the current single-formatter Play Store case (still 500 chars/locale).
- Adding a new formatter is now an additive change — no config-schema work needed.
- All tests pass; analyze and format clean.

**Commit message:** `refactor: move length-limit ownership into OutputFormatter`

### Task: Parting message with cleanup recipe on abort or dry-run

**Purpose:** Today, when shipnotes exits without completing a real ship — preflight failure, `--dry-run`, user rejects at human review, build fails — it leaves real artifacts on disk (a bumped `pubspec.yaml`, a `release_notes/v{version}/` directory, state files under `.shipnotes/state/`) and prints no guidance about what to do next. The user is left to figure out cleanup from a `git status` they may not have seen before. That's V1-quality friction at the worst possible moment (a failed/aborted ship). This task closes that loop with a clear parting message.

**What to do:**

1. At the top level (`bin/shipnotes.dart`), in *both* the success-but-dry-run path and the catch block, emit a parting message that:
   - Lists every artifact written but not committed, derived from the state files in `.shipnotes/state/` (state is the source of truth for which steps ran). Specifically: pubspec.yaml change if `02_version_bump.json` exists; release notes files if `04_generate_notes.json` exists.
   - Offers two clearly labeled paths forward:
     - **Resume**: `re-run shipnotes` (state is preserved; pipeline picks up at the first incomplete step).
     - **Discard and start fresh**: a copy-pasteable one-liner that reverts `pubspec.yaml`, removes the `release_notes/v{version}/` directory, and clears `.shipnotes/state/`.
   - Tells the user explicitly which they're in: "Dry run complete." vs. "Pipeline failed at step N (name)." vs. "Pipeline aborted at human review."

2. **Sample output:**

   ```
   Dry run complete. No commits made.

   Files written but not committed:
     pubspec.yaml (bumped 0.1.1+2 → 0.1.2+3)
     release_notes/v0.1.2+3/en.txt (450 chars)
     release_notes/v0.1.2+3/es.txt (480 chars)

   To resume: re-run shipnotes (state in .shipnotes/state/ is preserved).
   To discard and start fresh:
     git checkout -- pubspec.yaml
     rm -rf release_notes/v0.1.2+3/ .shipnotes/state/
   ```

   The recipe should use forward-slashes (work on cmd, PowerShell, and Unix shells) — equivalent to the existing convention everywhere else in the codebase.

3. State-file inspection lives in a small helper (e.g. `lib/src/cleanup_recipe.dart`) so it can be unit-tested without spawning a pipeline. The helper takes a working directory and returns a structured `ParteingMessage` (or similar) with the list of artifacts + the version + the recipe lines.

4. **Edge cases to handle:**
   - Step 4 ran but step 6 did not (notes written, not committed). → Show release_notes in the cleanup recipe.
   - Step 2 ran but step 4 did not (pubspec bumped, no notes). → Show pubspec.yaml only.
   - Neither step ran (preflight failed). → Show only `rm -rf .shipnotes/state/` (or omit the cleanup recipe entirely if there are no artifacts).
   - Pipeline completed a real ship (commit/tag/push succeeded). → No parting message — git history is the artifact.
   - User has pre-existing release_notes/v{old_version}/ directories from prior real ships. → The recipe must target only the current version's directory (`release_notes/v{new_version}/`), never `release_notes/` wholesale.

5. **Wiring.** `Pipeline.run` already throws on step failure. `bin/shipnotes.dart`'s `try/catch` already catches it. The new logic slots into the catch block (failure path) and immediately after `pipeline.run` returns (success path, gated on `options.dryRun`).

**Tests required:**

- `test/cleanup_recipe_test.dart` (minimum 4): pubspec-only case; pubspec + notes case; preflight-failed case (no state files for steps 2 or 4); per-version directory targeting (the recipe never matches an unrelated `release_notes/v0.1.0+1/`).
- `test/integration/full_pipeline_test.dart`: extend the existing dry-run-via-skip-confirmation flow to assert the parting message appears in the logger output (or stdout) with the expected artifact list.

**Acceptance:**

- After any non-shipping exit, the user sees a parting message with the cleanup recipe.
- The recipe targets the current version's artifacts only.
- All existing tests pass; new helper has its own unit tests.
- `dart analyze` clean; `dart format` clean.

**Commit message:** `feat: parting message with cleanup recipe on abort or dry-run`

---

## After V1

These are explicitly not V1 but worth knowing about:

- Real Android Publisher API integration for step 8 (upgrades the stub to a working uploader).
- A `--changelog` flag that also writes to `CHANGELOG.md` in keepachangelog format.
- Pre-published release candidate flow (`--rc`) that bumps to a pre-release version.
- pub.dev publication.
- The V2 "generic" refactor — add `PackageJsonVersionSource`, `AppStoreFormatter`, etc.

None of these block V1 acceptance. They become their own IMPLEMENTATION_PLAN.md when they're ready to be real.
