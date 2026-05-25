# Test Spec for runner mode sensor

Minimal spec used by S34 to drive `orchestrate-runner.sh --dry-run` in
each mode and assert the printed phase plan. Content is deliberately
plain backend (no UI keywords) so route detection picks BACKEND_ONLY
and avoids UI-specific phase branches that would confound mode assertions.
