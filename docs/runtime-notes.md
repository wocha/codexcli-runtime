# Runtime notes

An `apply_patch`/devpts/sandbox failure was observed with the strict-ish first
wrapper. The default runtime is intentionally less restrictive and does not use
`--cap-drop=ALL` or `--security-opt no-new-privileges`. The strict wrapper is
retained to compare whether those settings cause the apply_patch/devpts issue.
