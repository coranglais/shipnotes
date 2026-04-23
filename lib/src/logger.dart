/// Colored, level-aware CLI logger with secret redaction. ANSI codes
/// applied when stdout is a TTY; disabled otherwise. Redacts map keys
/// matching /key|secret|token|password/i.
library;
