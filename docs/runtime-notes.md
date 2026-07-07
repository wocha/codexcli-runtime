# Runtime notes

An `apply_patch`/devpts/sandbox failure was observed with the strict-ish first
wrapper. The default runtime is intentionally less restrictive and does not use
`--cap-drop=ALL` or `--security-opt no-new-privileges`. The strict wrapper is
retained to compare whether those settings cause the apply_patch/devpts issue.

## PDF source extraction

PDF migration workflows must extract text from the actual source PDFs. If
`pdftotext` is unavailable, or extraction is empty or unusable, Codex must stop
rather than reconstructing content from memory.

## Git hooks and repository trust

The runtime sets `core.hooksPath=/dev/null` inside the container so Git commands
run by Codex do not execute repository hooks. Normal mode still mounts the
workspace and Git common directory writable. An agent can write hook files or
modify `.git/config` in mounted repositories.

Treat `.git/hooks` and `.git/config` as agent-writable after a session in an
untrusted workspace. Review them before host-side commits, checkouts, or other
Git operations that may execute hooks or rely on repository-local config.
