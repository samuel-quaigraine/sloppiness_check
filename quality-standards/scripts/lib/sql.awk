# sql.awk: checks for one SQL file. Prints SEVERITY<TAB>file<TAB>line<TAB>id<TAB>message.
# Variables: in_pipeline=1 when the file sits in a load, refresh or pipeline folder.

function emit(sev, ln, id, msg) { printf "%s\t%s\t%d\t%s\t%s\n", sev, FILENAME, ln, id, msg }

{
  sub(/\r$/, "")
  low = tolower($0)
  sub(/--.*$/, "", low)                       # ignore line comments
  code[NR] = low
  text[NR] = tolower($0)
}

END {
  n = NR
  check_max_plus_one()
  if (!in_pipeline) exit
  check_insert_idempotent()
  check_create_if_not_exists()
  check_drop_if_exists()
  check_select_star()
  check_divide_by_aggregate()
}

# CHECK SQ01 ERROR ID generated with max(...) + 1, which collides under concurrent writers
function check_max_plus_one(   i) {
  for (i = 1; i <= n; i++)
    if (code[i] ~ /max[[:space:]]*\([^)]*\)[[:space:]]*\+[[:space:]]*1/)
      emit("ERROR", i, "SQ01", "ID from max()+1; use an identity column or sequence")
}

# CHECK SQ02 WARN pipeline INSERT INTO with no ON CONFLICT and no earlier DELETE/TRUNCATE of that table
function check_insert_idempotent(   i, j, stmt, tbl, prior) {
  for (i = 1; i <= n; i++) {
    if (!match(code[i], /insert[[:space:]]+into[[:space:]]+[a-z0-9_."]+/)) continue
    tbl = substr(code[i], RSTART, RLENGTH)
    sub(/insert[[:space:]]+into[[:space:]]+/, "", tbl); gsub(/"/, "", tbl)
    stmt = ""
    for (j = i; j <= n; j++) { stmt = stmt " " code[j]; if (code[j] ~ /;/) break }
    if (stmt ~ /on[[:space:]]+conflict/) continue
    prior = ""
    for (j = 1; j <= i; j++) prior = prior " " code[j]
    gsub(/[[:space:]]+/, " ", prior); gsub(/"/, "", prior)
    if (has_phrase(prior, "delete from " tbl) || has_phrase(prior, "truncate " tbl) \
        || has_phrase(prior, "truncate table " tbl)) continue
    emit("WARN", i, "SQ02", "INSERT INTO " tbl " may duplicate rows on rerun; add ON CONFLICT or delete the window first")
  }
}

# True when phrase occurs in s followed by a non-identifier character.
function has_phrase(s, phrase,   p, rest, nxt) {
  rest = s
  while ((p = index(rest, phrase)) > 0) {
    nxt = substr(rest, p + length(phrase), 1)
    if (nxt !~ /[a-z0-9_.]/) return 1
    rest = substr(rest, p + length(phrase))
  }
  return 0
}

# CHECK SQ03 ERROR pipeline CREATE TABLE/INDEX without IF NOT EXISTS (unless the header says drop-and-recreate)
function check_create_if_not_exists(   i) {
  if (header_says_recreate()) return
  for (i = 1; i <= n; i++) {
    if (code[i] !~ /(^|[^a-z_])create[[:space:]]+(unique[[:space:]]+|unlogged[[:space:]]+)?(table|index)([[:space:]]|$)/) continue
    if (code[i] ~ /if[[:space:]]+not[[:space:]]+exists/) continue
    emit("ERROR", i, "SQ03", "CREATE without IF NOT EXISTS fails on rerun; add it, or mark the header drop-and-recreate")
  }
}

function header_says_recreate(   i, hdr, inblock) {
  hdr = ""; inblock = 0
  for (i = 1; i <= n; i++) {
    if (inblock) { hdr = hdr " " text[i]; if (text[i] ~ /\*\//) inblock = 0; continue }
    if (text[i] ~ /^[[:space:]]*\/\*/) { hdr = hdr " " text[i]; inblock = (text[i] !~ /\*\//); continue }
    if (text[i] ~ /^[[:space:]]*(--|$)/) { hdr = hdr " " text[i]; continue }
    break
  }
  return hdr ~ /drop[- ]and[- ]recreate/
}

# CHECK SQ04 ERROR pipeline DROP without IF EXISTS
function check_drop_if_exists(   i) {
  for (i = 1; i <= n; i++)
    if (code[i] ~ /^[[:space:]]*drop[[:space:]]+/ && code[i] !~ /if[[:space:]]+exists/)
      emit("ERROR", i, "SQ04", "DROP without IF EXISTS fails on a first run; add IF EXISTS")
}

# CHECK SQ05 ERROR pipeline SELECT * instead of named columns
function check_select_star(   i) {
  for (i = 1; i <= n; i++) {
    if (code[i] !~ /select[[:space:]]+(distinct[[:space:]]+)?([a-z_][a-z0-9_]*\.)?\*/) continue
    if (code[i] ~ /exists[[:space:]]*\([[:space:]]*select[[:space:]]+\*/) continue
    emit("ERROR", i, "SQ05", "SELECT *; name the columns so schema changes can't alter the output")
  }
}

# CHECK SQ06 ERROR pipeline division by count( or sum( without NULLIF
function check_divide_by_aggregate(   i) {
  for (i = 1; i <= n; i++)
    if (code[i] ~ /\/[[:space:]]*(count|sum)[[:space:]]*\(/)
      emit("ERROR", i, "SQ06", "division by an aggregate can divide by zero; wrap it in NULLIF(..., 0)")
}
