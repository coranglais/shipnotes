/// Git implementation of `CommitSource`. Shells out to `git` via
/// `Process.run` with null-byte field separators so arbitrary commit
/// subjects round-trip safely.
library;
