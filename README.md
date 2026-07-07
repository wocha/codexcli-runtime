# codexcli-runtime

Local rootless Podman wrappers for running Codex CLI with only the current Git
repository mounted at `/workspace`.

## Install

Install Podman, clone this repository, and build the image:

```sh
podman build -t eigen-codexcli:latest .
```

Add symlinks from a directory already on your `PATH` (for example `~/bin`):

```sh
ln -s "$PWD/scripts/codexcli" ~/bin/codexcli
ln -s "$PWD/scripts/codexcli-login" ~/bin/codexcli-login
ln -s "$PWD/scripts/codexcli-strict" ~/bin/codexcli-strict
```

The wrappers keep Codex state in
`~/.local/share/codexcli/codex-home`. Set `CODEXCLI_IMAGE` to use a different
image tag.

The image includes Poppler PDF text extraction tools such as `pdftotext`,
`pdfinfo`, and `pdftohtml`.

`templates/codex-home/AGENTS.md` is a starter policy file for Codex home
directories. Copy it into `~/.local/share/codexcli/codex-home/AGENTS.md` if you
want these operating rules to apply across sessions.

## Modes

- `codexcli` is the normal mode. It uses the Codex `workspace-write` sandbox
  and approval-on-request without extra container capability restrictions.
- `codexcli-login` additionally exposes `127.0.0.1:1455` for the authentication
  callback. Use it only while authenticating, then return to `codexcli`.
- `codexcli-strict` adds `--cap-drop=ALL` and
  `--security-opt no-new-privileges` for sandbox compatibility comparisons.
- Append `--doctor` to any wrapper to check the image, tool versions, Git
  identity, PDF tooling, branch, and worktree status without launching Codex.

Named instances let you intentionally run more than one container for the same
checkout:

```sh
codexcli --instance review
codexcli --instance=review
CODEXCLI_INSTANCE=review codexcli
```

The `--instance` flag must appear before Codex arguments. `--instance NAME`
and `--instance=NAME` override `CODEXCLI_INSTANCE`. If a future Codex CLI
argument is named `--instance`, pass it after `--`, for example
`codexcli -- --instance value`.

All other positional arguments are passed unchanged to Codex.

## Repositories and worktrees

Run a wrapper from anywhere inside a Git checkout. The repository root is
found with `git rev-parse --show-toplevel`, so normal checkouts and linked Git
worktrees (whose `.git` is a file) are recognized. Only that root is mounted.

By default, container names combine the checkout basename with a short SHA-256
hash of its full path:

```text
codexcli-<workspace-slug>-<hash>
```

With an instance, the instance name is appended:

```text
codexcli-<workspace-slug>-<hash>-<instance>
```

Separate worktrees therefore have stable, distinct names and can run in
parallel. Named instances also have distinct container names. A wrapper refuses
to start when its exact container name already exists; inspect or remove that
container explicitly before retrying.

Named instances in the same checkout share the mounted workspace. Use them only
for read-only work or clearly disjoint files. For overlapping tracked-code
work, use separate Git worktrees instead. Container separation does not prevent
agents from editing the same files, index, or branch, so changes can be
overwritten or combined unpredictably.

All instances share `~/.local/share/codexcli/codex-home` by default. This is
useful for auth and config reuse, but sessions, history, and lock files may
also be shared.

See `docs/runtime-notes.md` for runtime caveats, including Git hook handling in
mounted repositories.
