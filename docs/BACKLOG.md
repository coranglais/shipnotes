# shipnotes — Backlog

<!-- format: house-rules backlog template v1.3 -->
<!-- instantiated from: house-rules, tag backlog-template-v1.3; 2026-10-30; dropped:
     milestone tag, Non-code id prefix, `gates` (shipnotes has one release stage,
     so `gates` would duplicate `blocker`; revisit when V2 pub.dev publishing adds
     a second); decisions log: Decision blocks -->

Deferred engineering work, parked findings, and known issues. Items enter here
when they are real but not blocking; they leave the live queue when they ship or
are explicitly declined, moving to **Closed** at the bottom of this file with a
`resolution` field. They are not deleted and ids are never reused — the
reasoning is the point, and a reader who finds no trace of a question will
re-derive it from scratch. A declined item whose rationale is *strategic* rather
than merely technical also earns an entry in the project's decisions log, which
for shipnotes is the item's own Decision block (see Dated addenda): this file
records that the item is closed, the Decision block records why the project went
the other way.

This file is the queue of record. If it isn't here, it isn't tracked — chat
transcripts are not storage.

**Scope:** engineering items only. shipnotes' own release logistics — version
declarations, what each tag carried — live in `CHANGELOG.md`. The V2 feature
roadmap (Android Publisher upload, further providers, formatters and version
sources, pub.dev publication) lives in `DESIGN.md` and the After V1 section of
`IMPLEMENTATION_PLAN.md`; an item enters here only when it is a concrete piece
of work with a verify story, not because the roadmap names it.

**Companion docs:** `DESIGN.md` is the standing architecture — what shipnotes
is, its non-goals, the nine-step pipeline and its extension seams. It is not
the decisions log; decisions live in Decision blocks on the items that
produced them. `IMPLEMENTATION_PLAN.md` is the V1 task spec and `PROGRESS.md`
is the running status log. There is no separate strategy doc. This file is
none of these — it is the list of things known to be wrong, missing, or
deferred.

## Log

Dated snapshots of what happened to this file as a whole: initial state,
verification passes, bulk triage. **Append-only.** An entry describes the file
as it was on that date and is never edited to stay current; a later entry
supersedes it. A reader who finds "no `agent` values changed" in a March entry
and a changed `agent` value in an April item should not be surprised, and a
parser should not treat any entry here as a claim about the present.

**2026-10-30 — Initial state:** created from house-rules template v1.3 (tag
`backlog-template-v1.3`). One item, 001 (preflight-hook), entered from a design
conversation and tree-checked at entry against `lib/src/pipeline.dart`,
`lib/src/steps/preflight.dart`, `lib/src/steps/commit_and_tag.dart`,
`lib/src/steps/step.dart`, and `bin/shipnotes.dart` at commit 6b68ce8. Nothing
was inherited from `PROGRESS.md` or `DESIGN.md`; the deferrals recorded there
(V1.1 exception classes, AOT distribution, a no-token dry-run, dry-run
resumability) stay where they are until triaged into items. No conflicts.

**2026-12-14 — Commit references corrected:** the repository's history was
rewritten on 2026-12-14 to change the author email, which changed every commit
hash. The one hash cited in this file, in the 2026-10-30 entry above and in
001 (preflight-hook)'s `verified` field, was replaced with its post-rewrite
equivalent (same commit, `docs: declare V1.0.1 released`). This is the one
edit made to an earlier Log entry; nothing else in it changed. No item's
status, fields, or claims changed.

**2026-12-14 — 002 entered:** 002 (readme-sample-output) added under Near-term
from the pre-publication audit, tree-checked at entry. 001 unchanged.

---

## Field conventions

Each item carries the same fields, in the same order. Machine-parseable by
design: this file is intended to feed an agent-driven triage or backlog
framework later, and the `agent` field is the triage decision that framework
will consume. Fields marked optional are omitted, not left blank, when they
do not apply. Field values and tags are written unquoted on field lines; a
consumer keys on the field line (`- **{field}:** ...`), never on a value
appearing anywhere in the file, so a value named in prose is not a hit.

- **`id`** — stable, never reused. Zero-padded numeric, assigned in order of
  entry. An item filed retroactively (fix landed before the entry existed)
  still gets the next id; say so in `entered`. Non-code items, if any, are
  numbered in the same sequence; there is no separate prefix.
- **`slug`** — not a field but part of the heading: `### {id} ({slug}) —
  {title}`. Kebab-case, two to four words, naming the item's subject so it
  stays true if the title is later corrected. Set once; never changed or
  reused. Required on every new item. Cite an item as `{id} ({slug})` — a
  bare id is a pointer only a machine can follow.
- **`area`** — subsystem. One of:
  - `preflight` (step 1 checks and the consuming-project hook contract)
  - `pipeline` (step orchestration, state and resumability, dry-run
    semantics, CLI flags, logger, parting message)
  - `sources` (commit and version sources: git log, release-tag lookup,
    pubspec read and write)
  - `notes` (LLM provider, prompt template, note generation and length
    retry, formatter output, the human-review pause)
  - `ship` (steps 6–8: release commit, tag, push, build, upload)
  - `config` (`shipnotes.yaml` schema, loader, validation, the example file)
  - `distribution` (shipnotes' own release tags, AOT builds, future pub.dev
    publishing — not the releases shipnotes performs for other projects)

  Keep it to these; a value used by one item belongs under a broader one.
- **`priority`** — `blocker` (cannot ship), `near-term` (ship-soon window),
  `deferred` (no date), `latent` (not currently reachable; guard against
  future reachability). May carry an inline reason after an em dash
  (`near-term — {why}`), as `agent` does, so a move between sections is
  explained on the line. On close the whole original value, annotation
  included, is kept inside `was {value} — no longer applicable`.
- **`agent`** — delegation triage. `yes` = mechanically verifiable, local
  change, small diff. `no` = requires a judgment call, a product decision, or
  touches something outside the repo. `triage` = not yet decided.
  **A `yes` here never authorizes a push.** Pushes remain the human review
  gate (HR-009, human-pushes).
  When a value changes, say why in the field itself (`yes — scoped {date};
  see Decision below`) so the history is on the line, not in git blame.
- **`verify`** — what proves the item done. An item with no verification story
  cannot be `agent: yes`. If an item has two halves with different verification
  stories, that is the signal to split it — or to say explicitly why it is one
  item. A migration or data change verifies per HR-023
  (migration-verification): against a restore of production data, not an
  empty database.
- **`source`** — where the finding came from (audit, dogfooding, code review,
  a doc section, a conversation), so the reasoning is recoverable.
- **`entered`** — when the item was added. Always present.
- **`verified`** — when this item's claims were last checked **against the
  tree**, as distinct from against another document. Cite the file and line
  or the commit that confirms the claim. `n/a` for items with nothing
  in-repo to check: console settings, filings, design notes — and say what
  the item is about instead. `not checked` is the honest value for an item
  that has never been tree-checked; it is a valid state, not a placeholder to
  hide. `pending` is not a value; use `not checked`.
- **`blocks`** — optional. What this item stands in front of: a feature, a
  doc section, another item. Present only when something real is waiting.
- **`resolution`** — present only on items under Closed: `shipped` or
  `declined`, with the date, the commits, a one-line outcome, and where
  each `verify` clause was seen met: in the tests, on a restore of
  production data, or on production itself. "Shipped" alone lets a clause
  nobody saw run pass as met. Live items omit it. A closed item keeps its
  original fields in place, with `priority` rewritten as `was {value} — no
  longer applicable` so nothing consuming this file mistakes it for live
  work. Where the fix taught something that outlives the bug, a
  **transferable mechanism** paragraph follows the addenda (see Item
  template), stating the general hazard in a form the next reader can
  recognize in unrelated code.

`verified` is the one that earns its place. An item sourced from another doc
and never tree-checked is how an already-fixed bug arrives as a live entry and
how an unbuilt screen gets described as shipped. A stale item looks exactly as
fresh as a live one without it, and an agent consuming this file takes every
entry at face value. **Backlog items sourced from another doc are checked
against the tree before entry, not inherited on the doc's authority.** An
instance whose initial population was assembled unchecked says so in its
first Log entry; that is the one deliberate exception.

### Dated addenda

An item accumulates understanding while it is live: what the bug actually is,
what the tree actually contains, what was decided. That understanding goes in
the item body as dated addenda, appended in order below the original body,
never rewritten. Three kinds, each a bold heading on its own line:

- **`Diagnosis ({date})`** — what investigation found: production data,
  reproduction, the actual mechanism. Replaces hypotheses in the original
  body without deleting them; the reader should be able to see what was
  guessed and what turned out to be true.
- **`Finding ({date})`** — what a tree check found when it disagrees with
  the item's original claim. The claim stays; the finding corrects it. A
  correction to the title, scope, or a number in the original body is a
  Finding; there is no fourth kind.
- **`Decision ({date})`** — a scope or design choice, with the alternative
  considered and why it lost. **Decision blocks are this project's decisions
  log.** shipnotes has no separate decisions file; a strategic decline lives
  here on the closed item, and the header's decisions-log reference says so.

The original body is written once, for a reader with none of the conversation.
Addenda are written the same way. An item with three addenda is not messy; it
is an item that was understood in stages, and the stages are the record. An
addendum that would change `agent`, `priority`, `verify`, or `verified` says
so at its end and the field is updated to match. A Finding is a tree check by
definition, so it always updates `verified` to its own date.

### Item template

```markdown
### {id} ({slug}) — {One-line title stating the problem, not the fix}

- **area:** {area}
- **priority:** {priority}[ — {reason}]
- **agent:** {yes | no | triage} — {reason, if no or triage}
- **verify:** {what proves it done}
- **source:** {origin}, {date}
- **entered:** {date}
- **verified:** {date} — {file:line, commit, or n/a — what}
- **blocks:** {optional}

{Body. What is wrong or missing, where in the tree, what the consequence
is, and anything the fixer needs to know that is not obvious from the diff —
including things NOT to do by reflex. Cross-reference related items by id
and slug. Write it for a reader who has none of the conversation that
produced it.}

**Diagnosis ({date})**

{Optional. See Dated addenda.}

**Finding ({date})**

{Optional. See Dated addenda.}

**Decision ({date})**

{Optional. See Dated addenda.}

**Transferable mechanism**

{Optional, Closed items only. The general hazard, stated so it can be
recognized in unrelated code.}
```

---

## Near-term

Items in the ship-soon window. Includes `blocker` items — there is no
separate Blockers section; the priority field carries it. If a blocker exists,
it is the first item here.

### 001 (preflight-hook) — shipnotes cannot stop a release that a consuming project's backlog says is not ready

- **area:** preflight
- **priority:** near-term — Cuando's `gates` field has no enforcement until this exists
- **agent:** no — hook contract has open design questions (below)
- **verify:** a consuming project's checker script that exits nonzero stops the release before any tag or build; `--allow-gate <id> --reason <text>` lets the same release proceed and the id and reason appear in the release tag message; a checker that exits zero is a no-op
- **source:** design conversation, 2026-09-25
- **entered:** 2026-10-30
- **verified:** 2026-10-30 — no hook point exists. `lib/src/pipeline.dart:50-92` runs the step list in order with no pre-step or pre-irreversible seam; the list is fixed at `bin/shipnotes.dart:174-184`, preflight first. `lib/src/steps/preflight.dart:134-160` runs only shipnotes-defined, config-gated checks; nothing under `lib/` or `bin/` runs an external script (no `hook`, `checker`, or `stage` identifier). The first irreversible step is `CommitAndTagStep.run`, `lib/src/steps/commit_and_tag.dart:103-119` (pubspec write, commit, tag, push); its tag message is the fixed `Release $tag` at line 82, which is where a waiver reason would be recorded. `StepOptions` (`lib/src/steps/step.dart:58-85`) and the arg parser (`bin/shipnotes.dart:25-81`) carry no gate or stage fields. Checked at commit 6b68ce8.

Cuando's backlog carries a `gates` field naming the release track an
item must be resolved before (e.g. `gates: closed`). Nothing enforces
it: shipnotes will tag and build regardless, and the only guard is the
human remembering. shipnotes is the release pipeline, so it is the
place a check can run at the right moment — but shipnotes is a general
tool and must not learn any project's backlog format. The mechanism is
a preflight hook: before the first irreversible step, shipnotes runs a
script supplied by the consuming project; nonzero exit stops the
release. What the script checks is the project's business.

Open questions, to be settled by Decision before implementation:

1. How allowed gate ids reach the checker. Lean: shipnotes passes them
   in (env var or args) and the checker excludes them; shipnotes never
   parses checker output.
2. Whether a reason is required per id when several are allowed.
3. Target stage. Lean: optional `--stage <name>`, passed through to the
   checker as an opaque string so shipnotes never learns track names.
4. Where the reason is recorded. Lean: tag message, and the release
   commit body if one exists.

Do not, by reflex: parse BACKLOG.md in shipnotes, hard-code Play track
names, or make `--allow-gate` bypass a `blocker` (blockers are not
waivable; that is the difference between `blocker` and `gates`).

**Decision (2026-09-25)**

Settled before this item was filed: shipnotes never parses a backlog;
the consuming project supplies the checker; the waiver shape is
`--allow-gate <id> --reason <text>`, recorded durably; `gates` is
stage-scoped and waivable, `blocker` is neither. Alternative
considered: shipnotes reads the backlog directly. Lost because it
couples a general tool to one project's document format and because
"nonzero exit stops" is the whole contract a project needs.

### 002 (readme-sample-output) — README shows no example of the multi-locale notes shipnotes generates

- **area:** notes
- **priority:** near-term — the repo is going public and the README describes the output without showing any
- **agent:** no — needs real dry-run output from the Cuando repo, which is outside this repo; the text must be supplied by the author, not written by whoever does the edit
- **verify:** README has a short sample section showing the commit subjects that went in and the generated notes for at least two locales; the notes are byte-for-byte what a real `--dry-run` wrote to `.shipnotes/dry-run/{locale}.txt`, and the section says which app and shipnotes version produced them
- **source:** pre-publication audit, 2026-12-14
- **entered:** 2026-12-14
- **verified:** 2026-12-14 — `README.md` has no sample or example-output section (headings run What it does … Dry-run, Design, Development, How this was built). The only note text in the tree is test data: `test/integration/full_pipeline_test.dart:366-377` is a hand-written mock response, and the step tests use stubs such as `'short'` / `'corto'`.

The README's main claim is that commits become release notes in several
languages, and a reader has to take that on trust: there is no example of
what comes out. The audit looked for a source inside the repo and found
none. The integration fixture is deliberately synthetic ("Added amazing
new capability", an `es` string with its accents dropped) and exists to
exercise the length-retry path, not to represent output quality.

What is needed is the output of a real dry-run against Cuando: the
`.shipnotes/dry-run/{locale}.txt` files for `en`, `es`, and ideally one
non-Latin locale (`ru`), plus the commit subjects that fed that run, so
the README can show input next to output. Keep it short; two or three
locales make the point and all six would bury the page.

Do not, by reflex: write plausible-looking notes by hand, lift the test
fixture into the README, or tidy the wording of real output. A sample that
was not generated by the tool is worse than no sample. If the real output
has a flaw worth hiding, that is a finding about the prompt, not a reason
to edit the sample.

---

## Deferred

Real, wanted, no date. Items here should still have a verify story, or an
honest `n/a until scoped`.

---

## Latent

Not currently reachable. Each is a guard against a future change making it
reachable — the entry exists so the guard is remembered, not so the fix is
scheduled. State what would make it reachable, and cross-reference the item
that would make it so.

---

## Non-code

Out-of-repo obligations that still need tracking — for shipnotes, the likely
candidates are the pub.dev package registration and publisher setup when V2
publishes, and anything about the Anthropic key's provisioning that is not
code. `verified: n/a` throughout. Items here take ids from the main sequence;
there is no separate prefix. Kept separate from the engineering queue so the
two are never mistaken for each other. Empty at instantiation.

---

## Closed

Shipped or declined. Kept rather than deleted, with ids never reused, so that a
question already settled is not re-derived from scratch. Nothing here is live
work.

A closed entry keeps the original fields (with `priority` marked no longer
applicable and `resolution` added), the original body, and any dated addenda
accumulated while the item was live, all in place. The body was written once
and is not restated on close. Where the fix taught something that outlives the
bug, a **transferable mechanism** paragraph follows the addenda, stating the
general hazard in a form the next reader can recognize in unrelated code.
