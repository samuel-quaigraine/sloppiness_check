# py.awk: checks for one Python file. Prints SEVERITY<TAB>file<TAB>line<TAB>id<TAB>message.
# Variables: is_test=1 for test modules; in_pipeline=1 for files under a pipeline folder.

function emit(sev, ln, id, msg) { printf "%s\t%s\t%d\t%s\t%s\n", sev, FILENAME, ln, id, msg }

{
  sub(/\r$/, "")
  raw[NR] = $0
  c = $0
  sub(/#.*$/, "", c)                          # ignore comments
  code[NR] = c
}

END {
  n = NR
  check_raises_exception()
  check_print()
  check_bare_except()
  check_unseeded_random()
  check_function_length()
  check_whole_file_reads()
}

# CHECK PY01 ERROR test asserts pytest.raises(Exception) instead of a specific exception
function check_raises_exception(   i) {
  for (i = 1; i <= n; i++)
    if (code[i] ~ /raises\([[:space:]]*(Base)?Exception[[:space:]]*[,)]/)
      emit("ERROR", i, "PY01", "pytest.raises(Exception) hides the real error; name the specific exception")
}

# CHECK PY02 ERROR print( in a non-test module instead of logging
function check_print(   i) {
  if (is_test) return
  for (i = 1; i <= n; i++)
    if (code[i] ~ /(^|[^A-Za-z0-9_.])print[[:space:]]*\(/)
      emit("ERROR", i, "PY02", "print() in a module; use the configured logger")
}

# CHECK PY03 ERROR bare except: or except Exception: pass
function check_bare_except(   i, j) {
  for (i = 1; i <= n; i++) {
    if (code[i] ~ /^[[:space:]]*except[[:space:]]*:/) {
      emit("ERROR", i, "PY03", "bare except: catches everything; name the exception"); continue
    }
    if (code[i] !~ /^[[:space:]]*except[[:space:]]+\(?[[:space:]]*(Base)?Exception[[:space:]]*\)?([[:space:]]+as[[:space:]]+[A-Za-z_]+)?[[:space:]]*:/) continue
    if (code[i] ~ /:[[:space:]]*pass[[:space:]]*$/) { emit("ERROR", i, "PY03", "exception swallowed with pass; handle or log and re-raise"); continue }
    for (j = i + 1; j <= n && code[j] ~ /^[[:space:]]*$/; j++) ;
    if (j <= n && code[j] ~ /^[[:space:]]*pass[[:space:]]*$/)
      emit("ERROR", i, "PY03", "exception swallowed with pass; handle or log and re-raise")
  }
}

# CHECK PY04 ERROR random. used with no seed anywhere in the file
function check_unseeded_random(   i) {
  for (i = 1; i <= n; i++)
    if (code[i] ~ /seed[[:space:]]*\(|random_state[[:space:]]*=|default_rng\([[:space:]]*[0-9A-Za-z_]/) return
  for (i = 1; i <= n; i++)
    if (code[i] ~ /(^|[^A-Za-z0-9_])random\./) {
      emit("ERROR", i, "PY04", "random values with no seed; set one so output is reproducible"); return
    }
}

# CHECK PY05 ERROR function longer than 50 lines
function check_function_length(   i, sp, ind, last) {
  sp = 0; last = 0
  for (i = 1; i <= n; i++) {
    if (code[i] ~ /^[[:space:]]*$/) continue
    match(code[i], /^[ \t]*/); ind = RLENGTH
    while (sp > 0 && ind <= fn_ind[sp]) { close_fn(sp, last); sp-- }
    if (code[i] ~ /^[[:space:]]*(async[[:space:]]+)?def[[:space:]]/) {
      fn_start[++sp] = i; fn_ind[sp] = ind
      fn_name[sp] = code[i]; sub(/^[[:space:]]*(async[[:space:]]+)?def[[:space:]]+/, "", fn_name[sp]); sub(/\(.*/, "", fn_name[sp])
    }
    last = i
  }
  while (sp > 0) { close_fn(sp, last); sp-- }
}

function close_fn(k, end_line,   len) {
  len = end_line - fn_start[k] + 1
  if (len > 50) emit("ERROR", fn_start[k], "PY05", "function " fn_name[k] "() is " len " lines; split it (limit 50)")
}

# CHECK PY06 WARN pipeline read_csv( without chunksize, or open( on a file read whole
function check_whole_file_reads(   i, reads_whole) {
  if (!in_pipeline) return
  reads_whole = 0
  for (i = 1; i <= n; i++) if (code[i] ~ /\.read\(\)|\.readlines\(\)|json\.load\(/) reads_whole = 1
  for (i = 1; i <= n; i++) {
    if (code[i] ~ /read_csv[[:space:]]*\(/ && code[i] !~ /chunksize|iterator[[:space:]]*=/)
      emit("WARN", i, "PY06", "read_csv loads the whole file; pass chunksize= or stream it")
    else if (reads_whole && code[i] ~ /(^|[^A-Za-z0-9_.])open[[:space:]]*\(/)
      emit("WARN", i, "PY06", "file is read whole into memory; iterate over lines or chunks")
  }
}
