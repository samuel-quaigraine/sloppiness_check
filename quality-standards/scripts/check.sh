#!/usr/bin/env bash
# check.sh: static checks for the quality-standards skill (grep/awk only).
#
# Usage:  check.sh [path ...]     check files and folders (default: current folder)
#         check.sh --list         list every check with its severity
# Output: one line per finding:  SEVERITY [ID] path:line  message
# Exit:   1 if any ERROR was found, otherwise 0. WARN lines never change the exit code.
#
# Each check lives in lib/*.awk under a "# CHECK <id> <severity> <what it catches>" comment.
# Edge cases handled: no files found (exit 0), paths with spaces, CRLF line endings, .env never read.
set -euo pipefail

readonly LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib"

log() { printf '%s check.sh: %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*" >&2; }

list_checks() {
  grep -h '^# CHECK ' "$LIB_DIR"/*.awk | sed 's/^# CHECK //' | sort
}

# All files under the given paths, skipping VCS, virtualenv and cache folders, and never .env.
find_files() {
  find "$@" \( -name .git -o -name node_modules -o -name .venv -o -name venv -o -name __pycache__ \) -prune \
    -o -type f ! -name .env ! -name '.env.*.local' -print
}

# Run the per-file checks that match the file's type.
check_one() {
  local f="$1" dir lower_dir in_pipeline=0 is_test=0 is_lib=0
  dir="$(dirname "$f")"
  lower_dir="$(printf '%s' "$dir" | tr '[:upper:]' '[:lower:]')"
  case "$f" in
    *.sh)
      [[ "$dir" =~ (^|/)lib$ ]] && is_lib=1
      awk -v is_lib="$is_lib" -f "$LIB_DIR/sh.awk" "$f" ;;
    *.sql)
      [[ "$lower_dir" =~ (load|refresh|pipeline) ]] && in_pipeline=1
      awk -v in_pipeline="$in_pipeline" -f "$LIB_DIR/sql.awk" "$f" ;;
    *.py)
      [[ "$lower_dir" =~ pipeline ]] && in_pipeline=1
      [[ "$(basename "$f")" =~ ^(test_.*|.*_test|conftest)\.py$ || "$dir" =~ (^|/)tests?(/|$) ]] && is_test=1
      awk -v in_pipeline="$in_pipeline" -v is_test="$is_test" -f "$LIB_DIR/py.awk" "$f" ;;
    *.md)
      awk -v kind=md -f "$LIB_DIR/text.awk" "$f" ;;
    *docker-compose*.y*ml | *compose.y*ml | *Dockerfile*)
      awk -v kind=image -f "$LIB_DIR/text.awk" "$f" ;;
    *requirements*.txt)
      awk -v kind=req -f "$LIB_DIR/text.awk" "$f" ;;
  esac
  case "$f" in
    *.sh | *.sql | *.py | *.md | *.y*ml | *.txt | *.toml | *.cfg | *.ini | *Dockerfile* | *.env.example)
      awk -v kind=any -f "$LIB_DIR/text.awk" "$f" ;;
  esac
}

# Format tab-separated findings and print the summary. Returns 1 if any ERROR.
report() {
  local findings="$1" errors warnings
  sort -t $'\t' -k2,2 -k3,3n "$findings" \
    | awk -F '\t' '{ printf "%-5s [%s] %s:%s  %s\n", $1, $4, $2, $3, $5 }'
  errors="$(grep -c '^ERROR' "$findings" || true)"
  warnings="$(grep -c '^WARN' "$findings" || true)"
  printf '\n%s error(s), %s warning(s)\n' "$errors" "$warnings"
  [[ "$errors" -eq 0 ]]
}

main() {
  if [[ "${1:-}" == "--list" ]]; then list_checks; return 0; fi
  [[ $# -eq 0 ]] && set -- .

  local f
  # Globals, not locals: the EXIT trap runs after main returns.
  findings="$(mktemp)"; file_list="$(mktemp)"
  trap 'rm -f "$findings" "$file_list"' EXIT

  find_files "$@" > "$file_list"
  log "checking $(wc -l < "$file_list" | tr -d ' ') file(s)"
  while IFS= read -r f; do check_one "$f"; done < "$file_list" >> "$findings"

  # Cross-file checks need every code file in one awk run.
  { grep -E '\.(sh|sql|py)$' "$file_list" || true; } | tr '\n' '\0' \
    | xargs -0 -r awk -f "$LIB_DIR/code.awk" >> "$findings"

  report "$findings"
}

main "$@"
