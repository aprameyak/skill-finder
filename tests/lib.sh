#!/usr/bin/env bash
PASSED=0
FAILED_COUNT=0

pass() {
  PASSED=$((PASSED + 1))
}

fail() {
  FAILED_COUNT=$((FAILED_COUNT + 1))
  echo "  FAIL: $1"
}

assert_eq() {
  if [ "$1" = "$2" ]; then
    pass
  else
    fail "$3 (expected '$1', got '$2')"
  fi
}

assert_contains() {
  case "$2" in
    *"$1"*) pass ;;
    *) fail "$3 (missing '$1')" ;;
  esac
}

assert_not_contains() {
  case "$2" in
    *"$1"*) fail "$3 (found '$1')" ;;
    *) pass ;;
  esac
}

assert_status() {
  if [ "$1" -eq "$2" ]; then
    pass
  else
    fail "$3 (expected status $1, got $2)"
  fi
}
