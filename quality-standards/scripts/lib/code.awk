# code.awk: checks across all code files (.sh, .sql, .py) at once.
# Prints SEVERITY<TAB>file<TAB>line<TAB>id<TAB>message.

function emit(sev, f, ln, id, msg) { printf "%s\t%s\t%d\t%s\t%s\n", sev, f, ln, id, msg }

FNR == 1 { files[++nf] = FILENAME }

{
  sub(/\r$/, "")
  total[FILENAME] = FNR
  t = $0
  gsub(/^[[:space:]]+|[[:space:]]+$/, "", t)
  gsub(/[[:space:]]+/, " ", t)
  if (t ~ /^(#|--)/ || length(t) < 8) next  # skip blanks, comments and short closers (fi, done, })
  k = ++cnt[FILENAME]
  sig[FILENAME, k] = t
  sig_line[FILENAME, k] = FNR
}

END {
  check_file_length()
  check_duplicate_blocks()
}

# CHECK CD01 ERROR code file longer than 300 lines
function check_file_length(   i, f) {
  for (i = 1; i <= nf; i++) {
    f = files[i]
    if (total[f] > 300) emit("ERROR", f, total[f], "CD01", total[f] " lines; split it by responsibility (limit 300)")
  }
}

# CHECK CD02 WARN the same 5+ line block appears in two files (copy-paste between scripts)
function check_duplicate_blocks(   i, f, k, m, key, pair) {
  for (i = 1; i <= nf; i++) {
    f = files[i]
    for (k = 1; k + 4 <= cnt[f]; k++) {
      key = sig[f, k]
      for (m = 1; m <= 4; m++) key = key "\n" sig[f, k + m]
      if (!(key in owner)) { owner[key] = f; owner_line[key] = sig_line[f, k]; continue }
      if (owner[key] == f) continue
      pair = owner[key] SUBSEP f
      if (pair in reported) continue
      reported[pair] = 1
      emit("WARN", f, sig_line[f, k], "CD02", "5+ line block also in " owner[key] ":" owner_line[key] "; extract a shared helper")
    }
  }
}
