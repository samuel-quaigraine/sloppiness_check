# sh.awk: checks for one shell script. Prints SEVERITY<TAB>file<TAB>line<TAB>id<TAB>message.
# Variables: is_lib=1 for files in a lib/ folder (sourced helpers, not run directly).

function emit(sev, ln, id, msg) { printf "%s\t%s\t%d\t%s\t%s\n", sev, FILENAME, ln, id, msg }

{ sub(/\r$/, ""); lines[NR] = $0 }

END {
  n = NR
  check_strict_mode()
  check_status_capture()
  check_logging_helper()
  check_error_echo()
  check_function_length()
  check_sleep_loops()
}

# CHECK SH01 ERROR script does not start strict mode with set -euo pipefail (lib/ files exempt)
function check_strict_mode(   i) {
  if (is_lib) return
  for (i = 1; i <= n; i++) if (lines[i] ~ /^[[:space:]]*set[[:space:]]+-E?euo[[:space:]]+pipefail/) return
  emit("ERROR", 1, "SH01", "no 'set -euo pipefail'; add it after the shebang")
}

# CHECK SH02 ERROR exit status read with 'rc=$?' on its own line, which set -e never reaches on failure
function check_status_capture(   i) {
  for (i = 1; i <= n; i++)
    if (lines[i] ~ /^[[:space:]]*[A-Za-z_][A-Za-z0-9_]*=\$\?/)
      emit("ERROR", i, "SH02", "status captured after the command; use 'cmd || rc=$?'")
}

# CHECK SH03 WARN script over 30 lines neither sources a shared library nor defines log()
function check_logging_helper(   i) {
  if (n <= 30) return
  for (i = 1; i <= n; i++) {
    if (lines[i] ~ /^[[:space:]]*(source|\.)[[:space:]]+[^[:space:]]/) return
    if (lines[i] ~ /^[[:space:]]*(function[[:space:]]+)?log[[:space:]]*\(\)/) return
  }
  emit("WARN", 1, "SH03", n " lines with no shared logging helper; source lib/common.sh or define log()")
}

# CHECK SH04 ERROR echo of an error message that is not sent to stderr (>&2)
function check_error_echo(   i, low) {
  for (i = 1; i <= n; i++) {
    low = tolower(lines[i])
    if (low ~ /^[[:space:]]*#/) continue
    # An error message opens with an error word or contains "error:". Result lines ("FAIL  test") are reports.
    if (low !~ /(^|[;&|({[:space:]])echo[[:space:]]+(-[a-z]+[[:space:]]+)*["']?(error|fatal|failed to|cannot|can't|could not|missing|not found)/ \
        && low !~ /(^|[;&|({[:space:]])echo[[:space:]].*error:/) continue
    if (low ~ />&2/) continue
    emit("ERROR", i, "SH04", "error message goes to stdout; send it to stderr with >&2 (or use log_error)")
  }
}

# CHECK SH05 ERROR function longer than 40 lines
function check_function_length(   i, infn, start, name, depth, opened, tmp, o, c, len) {
  infn = 0
  for (i = 1; i <= n; i++) {
    if (!infn && lines[i] ~ /^[[:space:]]*(function[[:space:]]+)?[A-Za-z_][A-Za-z0-9_:-]*[[:space:]]*\(\)/) {
      infn = 1; start = i; depth = 0; opened = 0
      name = lines[i]; sub(/^[[:space:]]*(function[[:space:]]+)?/, "", name); sub(/[[:space:]]*\(.*/, "", name)
    }
    if (!infn) continue
    tmp = lines[i]; o = gsub(/\{/, "", tmp)
    tmp = lines[i]; c = gsub(/\}/, "", tmp)
    depth += o - c
    if (o > 0) opened = 1
    if (opened && depth <= 0) {
      len = i - start + 1
      if (len > 40) emit("ERROR", start, "SH05", "function " name "() is " len " lines; split it (limit 40)")
      infn = 0
    }
  }
}

# CHECK SH06 ERROR sleep inside a while/until loop with no maximum-tries counter
function check_sleep_loops(   i, l, sp, k) {
  sp = 0
  for (i = 1; i <= n; i++) {
    l = lines[i]
    if (l ~ /^[[:space:]]*#/) continue
    if (l ~ /(^|[;&|[:space:]])(while|until)[[:space:]]/) { kind[++sp] = "w"; body[sp] = ""; sleep_at[sp] = 0 }
    else if (l ~ /(^|[;&|[:space:]])for[[:space:]]/) { kind[++sp] = "f"; body[sp] = ""; sleep_at[sp] = 0 }
    for (k = 1; k <= sp; k++) body[k] = body[k] "\n" l
    if (sp > 0 && l ~ /(^|[;&|[:space:]])sleep[[:space:]]/ && !sleep_at[sp]) sleep_at[sp] = i
    if (sp > 0 && l ~ /(^|[;&|[:space:]])done([;&|<>)[:space:]]|$)/) {
      if (kind[sp] == "w" && sleep_at[sp] && !has_counter(body[sp]))
        emit("ERROR", sleep_at[sp], "SH06", "sleep in a loop with no maximum tries; add a counter and fail after N tries")
      sp--
    }
  }
}

function has_counter(text,   t) {
  t = tolower(text)
  return t ~ /(tries|attempt|retr|max|limit|deadline|elapsed|timeout)/ && t ~ /(-ge|-gt|-le|-lt|\(\(|>=|<=)/
}
