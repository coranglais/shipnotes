/// State persistence for pipeline steps. Each step's output is written
/// to `.shipnotes/state/{NN}_{name}.json` in the target repo. Inputs
/// are hashed so stale state is detected on re-run.
library;
