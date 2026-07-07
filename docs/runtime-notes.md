# Runtime notes

An `apply_patch`/devpts/sandbox failure was observed with the strict-ish first
wrapper. The default runtime is intentionally less restrictive and does not use
`--cap-drop=ALL` or `--security-opt no-new-privileges`. The strict wrapper is
retained to compare whether those settings cause the apply_patch/devpts issue.

## PDF source extraction

PDF migration workflows must extract text from the actual source PDFs. If
`pdftotext` is unavailable, or extraction is empty or unusable, Codex must stop
rather than reconstructing content from memory.

## Project runtime images

Project images are the supported way to run repo-specific tools inside Codex.
The generic runtime intentionally does not include every project's dependencies,
and project images should be explicit and reviewable. Missing dependencies
should fail loudly instead of causing shims or local workarounds.

Project images may temporarily use `USER root` for `apt-get` or other install
steps, then should return to `USER codex`. The base runtime provides the
`codex` user and `/home/codex/.codex`, while the launcher may still override
the process user to the host UID/GID for bind-mounted workspace compatibility.

## Git hooks and repository trust

The runtime sets `core.hooksPath=/dev/null` inside the container so Git commands
run by Codex do not execute repository hooks. Normal mode still mounts the
workspace and Git common directory writable. An agent can write hook files or
modify `.git/config` in mounted repositories.

Treat `.git/hooks` and `.git/config` as agent-writable after a session in an
untrusted workspace. Review them before host-side commits, checkouts, or other
Git operations that may execute hooks or rely on repository-local config.

## Named instances

Named instances isolate container names and Codex writable state, not the
workspace. They do not isolate the Git index, current branch, or Git common
directory. Use them for read-only checks or clearly disjoint files; use separate
Git worktrees for real parallel implementation work.

Default runs use `~/.local/share/codexcli/codex-home`. Named instances use
`~/.local/share/codexcli/instances/<project-key>/<instance>/codex-home` and
seed that directory from the default Codex home on first use when the default
exists. The default Codex home is not moved or deleted.

`codexcli-login` parallelism is still limited by the fixed
`127.0.0.1:1455` login callback port.
