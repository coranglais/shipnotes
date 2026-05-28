# shipnotes

Automated release preparation for Flutter apps: git commits become multi-locale release notes, wrapped in a nine-step pipeline.

**Status:** V1 in development — not yet published.

## What it does

shipnotes runs a nine-step release pipeline against a Flutter project: preflight checks, version bump, commit collection, LLM-generated release notes in every configured locale, a human review pause, commit and tag, build, upload, and a summary. The LLM step uses the Anthropic API to turn your commit log into user-facing notes across multiple languages. Every step persists its output, so a failed run resumes from the first incomplete step on re-invocation.

## Why

Indie Flutter developers who ship to the Play Store lose hours per release to the same repetitive dance: version bumping, tagging, writing release notes in several languages, uploading an AAB. shipnotes exists to make that dance a single command. It was built for the Cuando app first, with a generic extension path planned once V1 has seen real-world use.

## Configuration

shipnotes reads its Anthropic API key from the `SHIPNOTES_ANTHROPIC_KEY` environment variable. Set it before invoking the CLI:

```sh
# Windows (cmd)
set SHIPNOTES_ANTHROPIC_KEY=sk-ant-...

# Windows (PowerShell)
$env:SHIPNOTES_ANTHROPIC_KEY = "sk-ant-..."

# macOS / Linux
export SHIPNOTES_ANTHROPIC_KEY=sk-ant-...
```

Provision the key at <https://console.anthropic.com/settings/keys>.

Use a key dedicated to shipnotes rather than reusing one master key across multiple tools. Per-tool keys make it easy to rotate, revoke, or audit usage for one tool without disrupting others, and they avoid silent collision with any other tool that reads the conventional `ANTHROPIC_API_KEY` name.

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
- Skipped: commit, tag, push, build, upload.

Combine with `--skip-confirmation` to preview non-interactively.

## Design

See [DESIGN.md](DESIGN.md) for architecture, non-goals, and the extension-seam design.
