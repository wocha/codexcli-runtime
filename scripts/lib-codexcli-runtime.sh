#!/usr/bin/env bash

codexcli_die() {
  printf 'codexcli: %s\n' "$*" >&2
  exit 1
}

codexcli_container_name() {
  local workspace_basename workspace_hash

  workspace_basename="$(basename "$CODEXCLI_WORKSPACE")"
  workspace_basename="$(printf '%s' "$workspace_basename" \
    | tr -c '[:alnum:]_.-' '-')"
  workspace_hash="$(printf '%s' "$CODEXCLI_WORKSPACE" \
    | sha256sum | cut -c 1-12)"

  printf 'codexcli-%s-%s\n' "$workspace_basename" "$workspace_hash"
}

codexcli_check_container_name() {
  local exists_status

  if podman container exists "$CODEXCLI_CONTAINER_NAME"; then
    codexcli_die "container already exists: $CODEXCLI_CONTAINER_NAME"
  else
    exists_status=$?
  fi

  if [ "$exists_status" -ne 1 ]; then
    codexcli_die "could not check container name: $CODEXCLI_CONTAINER_NAME"
  fi
}

codexcli_run() {
  local doctor=false
  local -a podman_args

  if [ "${1-}" = "--doctor" ]; then
    doctor=true
    shift
    [ "$#" -eq 0 ] || codexcli_die "--doctor does not accept arguments"
  fi

  command -v git >/dev/null 2>&1 || codexcli_die "git not found"
  command -v podman >/dev/null 2>&1 || codexcli_die "podman not found"
  command -v sha256sum >/dev/null 2>&1 || codexcli_die "sha256sum not found"

  CODEXCLI_WORKSPACE="$(git rev-parse --show-toplevel 2>/dev/null)" \
    || codexcli_die "current directory is not inside a Git repository"
  CODEXCLI_GIT_COMMON_DIR="$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" \
    || codexcli_die "could not resolve Git common directory"
  CODEXCLI_CONTAINER_NAME="$(codexcli_container_name)"
  CODEXCLI_HOME_HOST="${HOME}/.local/share/codexcli/codex-home"

  mkdir -p "$CODEXCLI_HOME_HOST"
  codexcli_check_container_name

  podman_args=(
    run --rm
    --name "$CODEXCLI_CONTAINER_NAME"
    --userns=keep-id
    --user "$(id -u):$(id -g)"
    --workdir /workspace
    --network slirp4netns:allow_host_loopback=false
    -e HOME=/home/codex
    -e CODEX_HOME=/home/codex/.codex
    -e 'GIT_AUTHOR_NAME=Timo Bigdon'
    -e GIT_AUTHOR_EMAIL=timo@bigdon.de
    -e 'GIT_COMMITTER_NAME=Timo Bigdon'
    -e GIT_COMMITTER_EMAIL=timo@bigdon.de
    -v "$CODEXCLI_WORKSPACE:/workspace:Z"
    -v "$CODEXCLI_HOME_HOST:/home/codex/.codex:Z"
  )

  if [ -f "$CODEXCLI_WORKSPACE/.git" ]; then
    podman_args+=(-v "$CODEXCLI_GIT_COMMON_DIR:$CODEXCLI_GIT_COMMON_DIR:Z")
  fi

  if [ "${CODEXCLI_LOGIN_PORT:-false}" = true ]; then
    podman_args+=(--publish 127.0.0.1:1455:1455)
  fi
  if [ "${CODEXCLI_STRICT:-false}" = true ]; then
    podman_args+=(--cap-drop=ALL --security-opt no-new-privileges)
  fi

  if [ "$doctor" = true ]; then
    exec podman "${podman_args[@]}" "$CODEXCLI_IMAGE" bash -lc '
      set -Eeuo pipefail
      git config --global user.name "Timo Bigdon"
      git config --global user.email "timo@bigdon.de"
      git config --local user.name "Timo Bigdon"
      git config --local user.email "timo@bigdon.de"
      pwd
      python3 --version
      node --version
      npm --version
      pdftotext -v 2>&1 | sed -n "1p"
      pdfinfo -v 2>&1 | sed -n "1p"
      codex --version
      git config user.name
      git config user.email
      git branch --show-current
      git status --short
    '
  fi

  podman_args+=(-it)
  exec podman "${podman_args[@]}" "$CODEXCLI_IMAGE" bash -lc '
    set -Eeuo pipefail
    git config --global user.name "Timo Bigdon"
    git config --global user.email "timo@bigdon.de"
    git config --local user.name "Timo Bigdon"
    git config --local user.email "timo@bigdon.de"
    exec codex --cd /workspace --sandbox workspace-write \
      --ask-for-approval on-request "$@"
  ' bash "$@"
}
