# Codex operating rules

This file is a template for a shared Codex home policy. Copy it to
`~/.local/share/codexcli/codex-home/AGENTS.md` to apply these rules across
runtime sessions.

## Working style

* Diagnose before editing.
* Prefer small, reviewable patches.
* Do not broaden scope unless explicitly asked.
* Preserve the user's current architecture and naming decisions.
* Use `main`, never `master`.

## Safety boundaries

* Do not modify files outside `/workspace`.
* Do not edit secrets, credentials, tokens, or authentication files.
* Do not run destructive commands such as `rm -rf`, `git reset --hard`, `git clean`, or force-push commands unless explicitly requested.
* Do not install global dependencies unless explicitly requested.
* Do not change `~/bin`, shell startup files, or system configuration unless the task is specifically about that runtime layer.

## Git workflow

* Inspect `git status --short` before making changes.
* Do not commit unless the user explicitly asks for a commit.
* Before proposing a commit, run relevant tests and `git diff --check`.
* Show the changed files and verification results before asking for commit approval.
* Prefer feature branches for non-trivial changes.

## Implementation rules

* Reuse existing project structure and conventions.
* Avoid large rewrites when a targeted patch solves the problem.
* Keep generated code simple and easy to review.
* Do not introduce new dependencies unless the user explicitly approves them.
* Prefer host commands using `python3` or project-local virtual environments; do not assume `python` exists.

## Communication

* Be direct and concise.
* Surface risks early.
* If a command fails, stop and explain the failure before trying broader fixes.
* Do not claim that something is verified unless a command or file check actually verified it.
