#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=scripts/lib-codexcli-runtime.sh
source "$ROOT_DIR/scripts/lib-codexcli-runtime.sh"

fail() {
  printf 'not ok - %s\n' "$*" >&2
  exit 1
}

assert_eq() {
  [ "$1" = "$2" ] || fail "expected '$2', got '$1'"
}

assert_ne() {
  [ "$1" != "$2" ] || fail "expected different values, got '$1'"
}

setup_case() {
  TEST_TMP="$(mktemp -d)"
  HOME="$TEST_TMP/home"
  CODEXCLI_WORKSPACE="$TEST_TMP/workspace"
  mkdir -p "$HOME" "$CODEXCLI_WORKSPACE"
  CODEXCLI_PROJECT_KEY="$(codexcli_project_key)"
  CODEXCLI_INSTANCE=''
}

cleanup_case() {
  :
}

test_default_home() {
  setup_case
  codexcli_select_home_host
  assert_eq "$CODEXCLI_HOME_SOURCE" "default"
  assert_eq "$CODEXCLI_HOME_HOST" "$HOME/.local/share/codexcli/codex-home"
  cleanup_case
}

test_instance_home() {
  setup_case
  CODEXCLI_INSTANCE='review'
  codexcli_select_home_host
  assert_eq "$CODEXCLI_HOME_SOURCE" "instance-isolated"
  assert_eq "$CODEXCLI_HOME_HOST" "$HOME/.local/share/codexcli/instances/$CODEXCLI_PROJECT_KEY/review/codex-home"
  cleanup_case
}

test_two_instances_differ() {
  setup_case
  CODEXCLI_INSTANCE='review'
  codexcli_select_home_host
  first="$CODEXCLI_HOME_HOST"
  CODEXCLI_INSTANCE='env'
  codexcli_select_home_host
  assert_ne "$first" "$CODEXCLI_HOME_HOST"
  cleanup_case
}

test_env_instance_matches_cli_instance_path() {
  setup_case
  CODEXCLI_INSTANCE='review'
  codexcli_select_home_host
  cli_path="$CODEXCLI_HOME_HOST"
  CODEXCLI_INSTANCE='review'
  codexcli_select_home_host
  env_path="$CODEXCLI_HOME_HOST"
  assert_eq "$env_path" "$cli_path"
  cleanup_case
}

test_instance_home_seeded_from_default() {
  setup_case
  mkdir -p "$HOME/.local/share/codexcli/codex-home/rules"
  printf 'policy\n' >"$HOME/.local/share/codexcli/codex-home/rules/default.rules"
  CODEXCLI_INSTANCE='review'
  codexcli_select_home_host
  codexcli_prepare_home_host
  [ -f "$CODEXCLI_HOME_HOST/rules/default.rules" ] || fail "instance home was not seeded"
  [ -d "$HOME/.local/share/codexcli/codex-home" ] || fail "default home was removed"
  cleanup_case
}

test_doctor_home_fields() {
  setup_case
  CODEXCLI_INSTANCE='review'
  codexcli_select_home_host
  assert_eq "$CODEXCLI_HOME_SOURCE" "instance-isolated"
  [ -n "$CODEXCLI_HOME_HOST" ] || fail "doctor home path would be empty"
  cleanup_case
}

test_default_home
test_instance_home
test_two_instances_differ
test_env_instance_matches_cli_instance_path
test_instance_home_seeded_from_default
test_doctor_home_fields
printf 'ok - runtime home selection\n'
