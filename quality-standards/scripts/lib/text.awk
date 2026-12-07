# text.awk: checks for docs, config and dependency files. Prints SEVERITY<TAB>file<TAB>line<TAB>id<TAB>message.
# Variables: kind = any | md | image | req.  "any" runs on every text file; the others add type checks.

function emit(sev, ln, id, msg) { printf "%s\t%s\t%d\t%s\t%s\n", sev, FILENAME, ln, id, msg }

{ sub(/\r$/, "") }

# CHECK TX01 ERROR leftover placeholder: TODO, TBD, FIXME, lorem ipsum or <repository-url>
kind == "any" && /(^|[^A-Za-z])(TODO|TBD|FIXME)([^A-Za-z]|$)|[Ll]orem ipsum|<repository-url>/ {
  emit("ERROR", FNR, "TX01", "placeholder left in the file; finish or remove it")
}

# CHECK TX02 ERROR literal password in a command, config or connection string
kind == "any" && FILENAME !~ /\.env\.example$/ && \
  (/[A-Z_]*PASSWORD[A-Z_]*[[:space:]]*[=:][[:space:]]*["']?[A-Za-z0-9]/ && !/environ|getenv|os\./ \
   || /postgres(ql)?:\/\/[^:\/[:space:]]+:[^@$[:space:]{]+@/) {
  emit("ERROR", FNR, "TX02", "literal password; read it from the environment or .env")
}

# CHECK MD01 WARN personal hedge in a doc ("as I understand", "I think", "I believe")
kind == "md" && tolower($0) ~ /as i understand|(^|[^a-z])i think([^a-z]|$)|(^|[^a-z])i believe([^a-z]|$)/ {
  emit("WARN", FNR, "MD01", "personal hedge; cite the requirement or the evidence instead")
}

# CHECK DP01 ERROR Docker image with no tag, :latest, or a major-only tag
kind == "image" && (/^[[:space:]]*image:[[:space:]]*[^[:space:]]/ || /^[[:space:]]*FROM[[:space:]]+[^[:space:]]/) {
  img = $0
  sub(/^[[:space:]]*(image:|FROM)[[:space:]]*/, "", img); sub(/[[:space:]].*$/, "", img); gsub(/["']/, "", img)
  tag = img; if (!sub(/^.*:/, "", tag) || tag == img) tag = ""
  if (img !~ /@sha256:/ && (tag == "" || tag == "latest" || tag ~ /^[0-9]+(-[a-z]+)?$/))
    emit("ERROR", FNR, "DP01", "image '" img "' is not pinned; use the full version (e.g. postgres:16.16)")
}

# CHECK DP02 ERROR requirement not pinned with ==
kind == "req" && !/^[[:space:]]*(#|-|$)/ && !/==/ {
  emit("ERROR", FNR, "DP02", "'" $0 "' is not pinned; use ==<exact version>")
}
