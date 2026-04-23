/// Pipeline orchestrator: runs the ordered list of steps, passes each
/// step's outputs to subsequent steps, and honors `--force` /
/// `--force-step` state-clearing semantics.
library;
