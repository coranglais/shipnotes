# shipnotes — Progress

This is the living status document for shipnotes. Claude Code updates it after every task. For architecture see `DESIGN.md`; for the task plan see `IMPLEMENTATION_PLAN.md`.

## Current status

**Phase:** Pre-development — plan review complete, awaiting human response before Task 1.

**Next task:** Task 1 — Repo scaffold (blocked on human response to Task 0 Review below).

## Task status

| # | Task | Status | Completed |
|---|---|---|---|
| 0 | Plan review | Done | 2026-04-18 |
| 1 | Repo scaffold | Not started | — |
| 2 | Config loader | Not started | — |
| 3 | Logger | Not started | — |
| 4 | Commit and version sources | Not started | — |
| 5 | LLM provider and prompt template | Not started | — |
| 6 | Output formatter | Not started | — |
| 7 | Pipeline, step base, state | Not started | — |
| 8 | Steps 1-3 (preflight, version, commits) | Not started | — |
| 9 | Steps 4-5 (generate notes, review) | Not started | — |
| 10 | Steps 6-9 (tag, build, upload stub, summary) | Not started | — |
| 11 | CLI entry + integration test | Not started | — |

## Task 0 Review

Read DESIGN.md and IMPLEMENTATION_PLAN.md end-to-end. The plan is coherent and thorough; the items below are the points worth resolving (or at least acknowledging) before Task 1 begins.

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

6. **Task 9 — unknown locale codes in `locales_human` map.** The hardcoded ISO-code-to-human-name map covers at least `[en, es, fr, ca, ru, cs]` from the example config. What if a future config lists `de` or `pt-BR`? Three options: (a) throw with a clear message, (b) fall back to the raw code, (c) fall back to the code and warn. Recommend (a) — fail loud, keep the map exhaustive, and add entries as needed. This matches the plan's general "fail loud" stance.

7. **Task 11 — how does the integration test override `BuildStep`'s command?** The plan says "Mocks the BuildStep's command to a no-op that touches the expected artifact file." Plausible mechanisms: (a) set `build_command: <benign shell command>` in the fixture's `shipnotes.yaml`, (b) subclass `BuildStep` in the test and inject it into the Pipeline, (c) add a test-only seam in StepOptions. Recommend (a) — it's the simplest and uses the real config path — e.g., a small Dart script or a `touch` command that creates the expected `.aab` path. This keeps Pipeline's public surface unchanged.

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

See "Task 0 Review" above. The items flagged there are the open questions for human resolution.

## Notes and deviations

*(Empty — to be populated by CC as tasks are completed.)*

## Follow-up work

- **AOT-compiled distribution.** `PromptTemplate.loadFromAsset` reads from the source tree; a `dart compile exe` binary cannot. V2 should either bundle prompts at compile time (e.g., via a build step that generates a Dart file from the `.prompt` files) or adopt a different asset-loading strategy. Not blocking V1.
