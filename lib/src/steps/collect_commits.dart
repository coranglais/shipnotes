/// Step 3 — collect commits: finds the last release tag via
/// `CommitSource`, collects commits since, filters by
/// `skip_prefixes`. Warns but does not fail if zero commits survive.
library;
