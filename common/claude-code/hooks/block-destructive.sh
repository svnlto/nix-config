#!/usr/bin/env bash
# PreToolUse(Bash) guard — blocks a small set of irreversible commands.
# Exit 2 tells Claude Code to deny the tool call and feeds stderr back so the
# model can self-correct. Layered defence on top of settings.json permissions
# (which only prefix-match the start of a command).
# Only each simple command's program is inspected, so quoted text can't trigger it.

set -uf

cmd=$(jq -r '.tool_input.command // ""')
[ -n "$cmd" ] || exit 0

block() {
  printf 'BLOCKED by block-destructive guard: %s\n' "$1" >&2
  exit 2
}

unquote() {
  local t=${1//\"/}
  printf '%s' "${t//\'/}"
}

dangerous_target() {
  # shellcheck disable=SC2016,SC2088 # matching the literal text the model typed
  case "$1" in
    / | /\* | '~' | '~/' | '~/*' | '$HOME' | '$HOME/' | '$HOME/*' | '${HOME}' | '${HOME}/' | '${HOME}/*' | "$HOME" | "$HOME/" | "$HOME/*") return 0 ;;
  esac
  return 1
}

check_rm() {
  local recursive=0 target=0 tok
  for tok in "$@"; do
    tok=$(unquote "$tok")
    case "$tok" in
      --recursive) recursive=1 ;;
      --*) ;;
      -*[rR]*) recursive=1 ;;
      *) dangerous_target "$tok" && target=1 ;;
    esac
  done
  [ "$recursive" = 1 ] && [ "$target" = 1 ] && block "recursive delete of / or \$HOME"
}

check_git() {
  while [ $# -gt 0 ]; do
    case "$1" in
      -C | -c) shift 2 ;;
      -*) shift ;;
      *) break ;;
    esac
  done
  [ "${1:-}" = push ] || return 0
  shift
  local force=0 lease=0 tok
  for tok in "$@"; do
    case "$tok" in
      --force-with-lease*) lease=1 ;;
      --force) force=1 ;;
      --*) ;;
      -*f*) force=1 ;;
      +?*) force=1 ;;
    esac
  done
  [ "$force" = 1 ] && [ "$lease" = 0 ] && block "git force push (use --force-with-lease)"
}

check_simple() {
  local -a w
  read -r -a w <<<"$1"
  [ ${#w[@]} -gt 0 ] || return 0

  local sudo=0
  while [ ${#w[@]} -gt 0 ]; do
    case "${w[0]}" in
      sudo) sudo=1 ;;
      -u | -g | -U | -C | -D | -h | -p | -r | -t) [ "$sudo" = 1 ] && w=("${w[@]:1}") ;;
      -*) [ "$sudo" = 1 ] || break ;;
      env | command | nohup | time | exec) ;;
      [A-Za-z_]*=*) ;;
      *) break ;;
    esac
    w=("${w[@]:1}")
  done
  [ ${#w[@]} -gt 0 ] || return 0

  local prog=${w[0]##*/}
  local args=("${w[@]:1}")
  case "$prog" in
    rm)
      [ "$sudo" = 1 ] && block "sudo rm"
      check_rm ${args[@]+"${args[@]}"}
      ;;
    git) check_git ${args[@]+"${args[@]}"} ;;
    dd)
      case " ${args[*]-} " in *" of=/dev/"*) block "raw write to a block device" ;; esac
      ;;
    mkfs | mkfs.*)
      case " ${args[*]-} " in *" /dev/"*) block "mkfs on a device" ;; esac
      ;;
  esac
}

while IFS= read -r simple; do
  check_simple "$simple"
done < <(printf '%s\n' "$cmd" | awk '{ gsub(/&&|\|\||[;|&()`{}]/, "\n"); print }')

exit 0
