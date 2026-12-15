#!/usr/bin/env bash
# agent-setup.sh -- point every installed coding agent's global instructions at one rules file.
#
#   status [--source FILE]             read-only: each agent's rules file, what is there, the budgets
#   link   [--source FILE] [--apply]   dry run unless --apply; --apply moves what is there to
#                                      <file>.bak-<stamp> and puts a symlink to the source in its place
#
# The source defaults to $AGENT_RULES, else ~/.agents/AGENTS.md. Only agents whose directory
# exists are touched: install an agent, run it once, then run `link` again.
set -u

usage() { sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; exit 64; }

cmd="${1:-}"; [ -n "$cmd" ] || usage; shift
src="${AGENT_RULES:-$HOME/.agents/AGENTS.md}"; apply=0
while [ $# -gt 0 ]; do
  case "$1" in
    --source) [ $# -ge 2 ] || usage; src="$2"; shift 2 ;;
    --apply) apply=1; shift ;;
    *) usage ;;
  esac
done
case "$cmd" in status|link) ;; *) usage ;; esac
[ -f "$src" ] || { echo "source not found: $src (write it first, or pass --source FILE)" >&2; exit 1; }
case "$src" in /*) ;; *) src="$(cd "$(dirname "$src")" && pwd -P)/$(basename "$src")" ;; esac

codex_home="${CODEX_HOME:-$HOME/.codex}"
# name|directory that marks it installed|global rules file|files that shadow or double it
agents() {
  printf '%s\n' \
    "claude|$HOME/.claude|$HOME/.claude/CLAUDE.md|" \
    "codex|$codex_home|$codex_home/AGENTS.md|$codex_home/AGENTS.override.md" \
    "opencode|$HOME/.config/opencode|$HOME/.config/opencode/AGENTS.md|" \
    "gemini+antigravity|$HOME/.gemini|$HOME/.gemini/GEMINI.md|$HOME/.gemini/AGENTS.md $HOME/.gemini/config/AGENTS.md $HOME/.gemini/config/GEMINI.md"
}

bytes() { wc -c < "$1" | tr -d ' '; }

state() {  # prints the target's state: linked | link:<dest> | same | differs | missing
  local t="$1"
  if [ -L "$t" ]; then
    local d; d="$(readlink "$t")"
    if [ "$d" = "$src" ]; then echo linked; else echo "link:$d"; fi
  elif [ -f "$t" ]; then
    if cmp -s "$t" "$src"; then echo same; else echo differs; fi
  else
    echo missing
  fi
}

stamp="$(date +%Y%m%d-%H%M%S)"
rc=0
while IFS='|' read -r name dir target shadows; do
  if [ ! -d "$dir" ]; then echo "$name: not installed ($dir missing)"; continue; fi
  s="$(state "$target")"
  case "$s" in
    linked) msg="linked to the source" ;;
    link:*) msg="a link to ${s#link:}, not the source" ;;
    same) msg="its own copy, identical to the source ($(bytes "$target") bytes)" ;;
    differs) msg="its own file, $(bytes "$target") bytes, different from the source" ;;
    missing) msg="no global rules file" ;;
  esac
  echo "$name: $target -- $msg"
  for f in $shadows; do
    [ -e "$f" ] && echo "  also read: $f ($(bytes "$f") bytes) -- remove it or keep it empty, or the rules load twice or are overridden"
  done
  [ "$name" = opencode ] && [ "$s" = missing ] && echo "  opencode falls back to ~/.claude/CLAUDE.md while this file is missing"
  [ "$cmd" = link ] || continue
  [ "$s" = linked ] && continue
  case "$s" in
    missing) plan="link it" ;;
    *) plan="move it to $target.bak-$stamp, then link it" ;;
  esac
  if [ "$apply" = 1 ]; then
    if [ "$s" != missing ]; then mv "$target" "$target.bak-$stamp" || { rc=1; continue; }; fi
    ln -s "$src" "$target" && echo "  done: $plan" || rc=1
  else
    echo "  would $plan (dry run: add --apply)"
  fi
done <<EOF
$(agents)
EOF

n="$(bytes "$src")"
echo "source: $src -- $n bytes"
[ "$n" -gt 24000 ] && echo "  over 24,000 bytes: Antigravity truncates a rules file past that"
root="$(git rev-parse --show-toplevel 2>/dev/null)" && {
  total="$n"; d="$(pwd -P)"
  while :; do
    for f in "$d/AGENTS.override.md" "$d/AGENTS.md"; do
      [ -f "$f" ] && { total=$(( total + $(bytes "$f") )); break; }
    done
    [ "$d" = "$root" ] || [ "$d" = / ] && break
    d="$(dirname "$d")"
  done
  echo "codex chain here (source + AGENTS.md files from $root down): $total of 32768 bytes"
  [ "$total" -gt 32768 ] && echo "  over: Codex stops reading at project_doc_max_bytes (32 KiB) unless it is raised"
}
exit "$rc"
