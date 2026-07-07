#!/usr/bin/env bash

codexcli_die() {
  printf 'codexcli: %s\n' "$*" >&2
  exit 1
}

codexcli_container_name() {
  printf 'codexcli-%s\n' "$(codexcli_project_key)"
}

codexcli_project_key() {
  local workspace_basename workspace_hash

  workspace_basename="$(basename "$CODEXCLI_WORKSPACE")"
  workspace_basename="$(printf '%s' "$workspace_basename" \
    | tr -c '[:alnum:]_.-' '-')"
  workspace_hash="$(printf '%s' "$CODEXCLI_WORKSPACE" \
    | sha256sum | cut -c 1-12)"

  printf '%s-%s\n' "$workspace_basename" "$workspace_hash"
}

codexcli_validate_instance() {
  case "$1" in
    ''|*[!abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_.-]*)
      codexcli_die "invalid instance name: use only letters, numbers, dot, underscore, and dash"
      ;;
  esac
}

codexcli_validate_image() {
  case "$1" in
    ''|*[[:space:][:cntrl:]]*)
      codexcli_die "invalid image: must not be empty or contain whitespace/control characters"
      ;;
  esac
}

codexcli_effective_container_name() {
  if [ -n "$CODEXCLI_INSTANCE" ]; then
    printf '%s-%s\n' "$CODEXCLI_BASE_CONTAINER_NAME" "$CODEXCLI_INSTANCE"
  else
    printf '%s\n' "$CODEXCLI_BASE_CONTAINER_NAME"
  fi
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

codexcli_git_config_value() {
  local key value

  key="$1"
  value="$(git -C "$CODEXCLI_WORKSPACE" config --get "$key" 2>/dev/null || true)"
  if [ -z "$value" ]; then
    value="$(git config --global --get "$key" 2>/dev/null || true)"
  fi

  printf '%s' "$value"
}

codexcli_require_git_identity() {
  CODEXCLI_GIT_USER_NAME="$(codexcli_git_config_value user.name)"
  CODEXCLI_GIT_USER_EMAIL="$(codexcli_git_config_value user.email)"

  if [ -z "$CODEXCLI_GIT_USER_NAME" ] || [ -z "$CODEXCLI_GIT_USER_EMAIL" ]; then
    codexcli_die "Git identity is not configured. Set git config --global user.name and user.email on the host."
  fi
}

codexcli_project_env_files() {
  local file found=''
  local -a files=(
    requirements.txt
    pyproject.toml
    flake.nix
    .devcontainer/devcontainer.json
    Containerfile
  )

  for file in "${files[@]}"; do
    if [ -e "$CODEXCLI_WORKSPACE/$file" ]; then
      if [ -n "$found" ]; then
        found="$found, $file"
      else
        found="$file"
      fi
    fi
  done

  printf '%s' "${found:-<none>}"
}

codexcli_default_home_host() {
  printf '%s/.local/share/codexcli/codex-home\n' "$HOME"
}

codexcli_instance_home_host() {
  printf '%s/.local/share/codexcli/instances/%s/%s/codex-home\n' \
    "$HOME" "$CODEXCLI_PROJECT_KEY" "$CODEXCLI_INSTANCE"
}

codexcli_select_home_host() {
  CODEXCLI_DEFAULT_HOME_HOST="$(codexcli_default_home_host)"
  if [ -n "$CODEXCLI_INSTANCE" ]; then
    CODEXCLI_HOME_HOST="$(codexcli_instance_home_host)"
    CODEXCLI_HOME_SOURCE="instance-isolated"
  else
    CODEXCLI_HOME_HOST="$CODEXCLI_DEFAULT_HOME_HOST"
    CODEXCLI_HOME_SOURCE="default"
  fi
}

codexcli_prepare_home_host() {
  if [ "$CODEXCLI_HOME_SOURCE" = "instance-isolated" ]; then
    if [ ! -d "$CODEXCLI_HOME_HOST" ]; then
      mkdir -p "$(dirname "$CODEXCLI_HOME_HOST")"
      if [ -d "$CODEXCLI_DEFAULT_HOME_HOST" ]; then
        cp -a "$CODEXCLI_DEFAULT_HOME_HOST" "$CODEXCLI_HOME_HOST"
      else
        mkdir -p "$CODEXCLI_HOME_HOST"
      fi
    fi
  else
    mkdir -p "$CODEXCLI_HOME_HOST"
  fi
}

codexcli_home_writable_status() {
  if [ -d "$CODEXCLI_HOME_HOST" ] && [ -w "$CODEXCLI_HOME_HOST" ]; then
    printf 'writable'
  elif [ -e "$CODEXCLI_HOME_HOST" ]; then
    printf 'not writable'
  else
    printf 'not created'
  fi
}

codexcli_run() {
  local doctor=false
  local git_common_mount workspace_mount
  local cli_instance_set=false
  local cli_image=''
  local cli_image_set=false
  local env_instance_set=false
  local env_image_set=false
  local wrapper_ended=false
  local -a podman_args

  if [ "${CODEXCLI_INSTANCE+x}" = x ]; then
    env_instance_set=true
  else
    CODEXCLI_INSTANCE=''
  fi
  if [ "${CODEXCLI_IMAGE+x}" = x ]; then
    env_image_set=true
  else
    CODEXCLI_IMAGE=''
  fi

  while [ "$#" -gt 0 ]; do
    case "$1" in
      --image)
        shift
        [ "$#" -gt 0 ] || codexcli_die "--image requires a value"
        case "$1" in
          --|--doctor|--instance|--instance=*|--image|--image=*|--*)
            codexcli_die "--image requires a value"
            ;;
        esac
        cli_image="$1"
        cli_image_set=true
        codexcli_validate_image "$cli_image"
        shift
        ;;
      --image=*)
        cli_image="${1#--image=}"
        cli_image_set=true
        codexcli_validate_image "$cli_image"
        shift
        ;;
      --instance)
        shift
        [ "$#" -gt 0 ] || codexcli_die "--instance requires a value"
        case "$1" in
          --|--doctor|--instance|--instance=*|--image|--image=*)
            codexcli_die "--instance requires a value"
            ;;
        esac
        CODEXCLI_INSTANCE="$1"
        cli_instance_set=true
        codexcli_validate_instance "$CODEXCLI_INSTANCE"
        shift
        ;;
      --instance=*)
        CODEXCLI_INSTANCE="${1#--instance=}"
        cli_instance_set=true
        codexcli_validate_instance "$CODEXCLI_INSTANCE"
        shift
        ;;
      --doctor)
        doctor=true
        shift
        ;;
      --)
        shift
        wrapper_ended=true
        break
        ;;
      *)
        break
        ;;
    esac
  done

  if [ "$cli_instance_set" = false ] && [ "$env_instance_set" = true ]; then
    [ -n "$CODEXCLI_INSTANCE" ] || codexcli_die "CODEXCLI_INSTANCE must not be empty"
    codexcli_validate_instance "$CODEXCLI_INSTANCE"
  fi
  if [ "$cli_image_set" = true ]; then
    CODEXCLI_RUNTIME_IMAGE="$cli_image"
    CODEXCLI_RUNTIME_IMAGE_SOURCE="CLI --image"
  elif [ "$env_image_set" = true ]; then
    codexcli_validate_image "$CODEXCLI_IMAGE"
    CODEXCLI_RUNTIME_IMAGE="$CODEXCLI_IMAGE"
    CODEXCLI_RUNTIME_IMAGE_SOURCE="CODEXCLI_IMAGE"
  else
    CODEXCLI_RUNTIME_IMAGE="${CODEXCLI_DEFAULT_IMAGE:-}"
    CODEXCLI_RUNTIME_IMAGE_SOURCE="default"
    codexcli_validate_image "$CODEXCLI_RUNTIME_IMAGE"
  fi

  if [ "$doctor" = true ] && [ "$#" -gt 0 ]; then
    codexcli_die "--doctor does not accept Codex arguments"
  fi

  if [ "$wrapper_ended" = false ]; then
    for arg in "$@"; do
      case "$arg" in
        --)
          break
          ;;
        --instance|--instance=*)
          codexcli_die "--instance must appear before Codex arguments; use -- to pass it to Codex"
          ;;
        --image|--image=*)
          codexcli_die "--image must appear before Codex arguments; use -- to pass it to Codex"
          ;;
      esac
    done
  fi

  command -v git >/dev/null 2>&1 || codexcli_die "git not found"
  command -v podman >/dev/null 2>&1 || codexcli_die "podman not found"
  command -v sha256sum >/dev/null 2>&1 || codexcli_die "sha256sum not found"

  CODEXCLI_WORKSPACE="$(git rev-parse --show-toplevel 2>/dev/null)" \
    || codexcli_die "current directory is not inside a Git repository"
  CODEXCLI_GIT_COMMON_DIR="$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" \
    || codexcli_die "could not resolve Git common directory"
  CODEXCLI_PROJECT_KEY="$(codexcli_project_key)"
  CODEXCLI_BASE_CONTAINER_NAME="$(codexcli_container_name)"
  CODEXCLI_CONTAINER_NAME="$(codexcli_effective_container_name)"
  CODEXCLI_INSTANCE_DISPLAY="${CODEXCLI_INSTANCE:-<default>}"
  codexcli_select_home_host
  codexcli_require_git_identity
  if [ "$doctor" = true ]; then
    CODEXCLI_PROJECT_ENV_FILES="$(codexcli_project_env_files)"
  fi

  if [ "$doctor" = false ]; then
    codexcli_prepare_home_host
    workspace_mount="$CODEXCLI_WORKSPACE:/workspace:Z"
    git_common_mount="$CODEXCLI_GIT_COMMON_DIR:$CODEXCLI_GIT_COMMON_DIR:Z"
  else
    CODEXCLI_HOME_WRITABLE="$(codexcli_home_writable_status)"
    workspace_mount="$CODEXCLI_WORKSPACE:/workspace:ro"
    git_common_mount="$CODEXCLI_GIT_COMMON_DIR:$CODEXCLI_GIT_COMMON_DIR:ro"
  fi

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
    -e GIT_CONFIG_COUNT=3
    -e GIT_CONFIG_KEY_0=user.name
    -e "GIT_CONFIG_VALUE_0=$CODEXCLI_GIT_USER_NAME"
    -e GIT_CONFIG_KEY_1=user.email
    -e "GIT_CONFIG_VALUE_1=$CODEXCLI_GIT_USER_EMAIL"
    -e GIT_CONFIG_KEY_2=core.hooksPath
    -e GIT_CONFIG_VALUE_2=/dev/null
    -e "GIT_AUTHOR_NAME=$CODEXCLI_GIT_USER_NAME"
    -e "GIT_AUTHOR_EMAIL=$CODEXCLI_GIT_USER_EMAIL"
    -e "GIT_COMMITTER_NAME=$CODEXCLI_GIT_USER_NAME"
    -e "GIT_COMMITTER_EMAIL=$CODEXCLI_GIT_USER_EMAIL"
    -v "$workspace_mount"
  )

  if [ "$doctor" = true ]; then
    podman_args+=(
      --security-opt label=disable
      -e GIT_OPTIONAL_LOCKS=0
      -e "CODEXCLI_DOCTOR_WORKSPACE=$CODEXCLI_WORKSPACE"
      -e "CODEXCLI_DOCTOR_PROJECT_KEY=$CODEXCLI_PROJECT_KEY"
      -e "CODEXCLI_DOCTOR_BASE_CONTAINER_NAME=$CODEXCLI_BASE_CONTAINER_NAME"
      -e "CODEXCLI_DOCTOR_INSTANCE=$CODEXCLI_INSTANCE_DISPLAY"
      -e "CODEXCLI_DOCTOR_CONTAINER_NAME=$CODEXCLI_CONTAINER_NAME"
      -e "CODEXCLI_DOCTOR_RUNTIME_IMAGE=$CODEXCLI_RUNTIME_IMAGE"
      -e "CODEXCLI_DOCTOR_RUNTIME_IMAGE_SOURCE=$CODEXCLI_RUNTIME_IMAGE_SOURCE"
      -e "CODEXCLI_DOCTOR_PROJECT_ENV_FILES=$CODEXCLI_PROJECT_ENV_FILES"
      -e "CODEXCLI_DOCTOR_HOME_HOST=$CODEXCLI_HOME_HOST"
      -e "CODEXCLI_DOCTOR_HOME_SOURCE=$CODEXCLI_HOME_SOURCE"
      -e "CODEXCLI_DOCTOR_HOME_WRITABLE=$CODEXCLI_HOME_WRITABLE"
      -e "CODEXCLI_DOCTOR_USER_EXPECTATION=host uid/gid via --userns=keep-id"
    )
  else
    podman_args+=(-v "$CODEXCLI_HOME_HOST:/home/codex/.codex:Z")
  fi

  if [ -f "$CODEXCLI_WORKSPACE/.git" ]; then
    podman_args+=(-v "$git_common_mount")
  fi

  if [ "${CODEXCLI_LOGIN_PORT:-false}" = true ]; then
    podman_args+=(--publish 127.0.0.1:1455:1455)
  fi
  if [ "${CODEXCLI_STRICT:-false}" = true ]; then
    podman_args+=(--cap-drop=ALL --security-opt no-new-privileges)
  fi

  if [ "$doctor" = true ]; then
    exec podman "${podman_args[@]}" "$CODEXCLI_RUNTIME_IMAGE" bash -lc '
      set -Eeuo pipefail
      print_git_config() {
        printf "%s: " "$1"
        git config --get "$2" || printf "<not configured>\n"
      }

      printf "workspace: %s\n" "$CODEXCLI_DOCTOR_WORKSPACE"
      printf "project key: %s\n" "$CODEXCLI_DOCTOR_PROJECT_KEY"
      printf "base container name: %s\n" "$CODEXCLI_DOCTOR_BASE_CONTAINER_NAME"
      printf "instance: %s\n" "$CODEXCLI_DOCTOR_INSTANCE"
      printf "effective container name: %s\n" "$CODEXCLI_DOCTOR_CONTAINER_NAME"
      printf "runtime image: %s\n" "$CODEXCLI_DOCTOR_RUNTIME_IMAGE"
      printf "runtime image source: %s\n" "$CODEXCLI_DOCTOR_RUNTIME_IMAGE_SOURCE"
      printf "project environment files: %s\n" "$CODEXCLI_DOCTOR_PROJECT_ENV_FILES"
      printf "selected Codex home: %s\n" "$CODEXCLI_DOCTOR_HOME_HOST"
      printf "Codex home source: %s\n" "$CODEXCLI_DOCTOR_HOME_SOURCE"
      printf "Codex home writable check: %s\n" "$CODEXCLI_DOCTOR_HOME_WRITABLE"
      printf "container CODEX_HOME: %s\n" "$CODEX_HOME"
      printf "container user expectation: %s\n" "$CODEXCLI_DOCTOR_USER_EXPECTATION"
      printf "doctor mode: temporary Codex home; workspace and Git mounts are read-only\n"
      pwd
      python3 --version
      node --version
      npm --version
      pdftotext -v 2>&1 | sed -n "1p"
      pdfinfo -v 2>&1 | sed -n "1p"
      codex --version
      print_git_config "git user.name" user.name
      print_git_config "git user.email" user.email
      print_git_config "git core.hooksPath" core.hooksPath
      git branch --show-current
      git status --short
    '
  fi

  podman_args+=(-it)
  exec podman "${podman_args[@]}" "$CODEXCLI_RUNTIME_IMAGE" bash -lc '
    set -Eeuo pipefail
    exec codex --cd /workspace --sandbox workspace-write \
      --ask-for-approval on-request "$@"
  ' bash "$@"
}
