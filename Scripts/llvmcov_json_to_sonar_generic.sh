#!/usr/bin/env bash
set -euo pipefail

# Convert llvm-cov JSON export (from `swift test --show-codecov-path`) into
# Sonar generic coverage XML.
# Usage:
#   llvmcov_json_to_sonar_generic.sh <llvmcov-json> <output-xml> <repo-root>

if [[ $# -ne 3 ]]; then
  echo "usage: llvmcov_json_to_sonar_generic.sh <llvmcov-json> <output-xml> <repo-root>" >&2
  exit 2
fi

json_path="$1"
output_xml="$2"
repo_root="$3"

normalize_repo_root() {
  local value="$1"
  if [[ ! -d "$value" ]]; then
    echo "invalid repo root: $value" >&2
    exit 1
  fi

  if command -v realpath >/dev/null 2>&1; then
    value="$(realpath "$value")"
  else
    value="$(cd "$value" && pwd -P)"
  fi

  while [[ "$value" != "/" && "$value" == */ ]]; do
    value="${value%/}"
  done
  printf '%s' "$value"
}

repo_root="$(normalize_repo_root "$repo_root")"
repo_prefix="$repo_root"
if [[ "$repo_prefix" != "/" ]]; then
  repo_prefix="$repo_prefix/"
fi

if [[ ! -f "$json_path" ]]; then
  echo "invalid llvm-cov json path: $json_path" >&2
  exit 1
fi

mkdir -p "$(dirname "$output_xml")"

tmp_lines="$(mktemp)"
tmp_agg="$(mktemp)"
trap 'rm -f "$tmp_lines" "$tmp_agg"' EXIT

# Segment tuple shape:
# [line, col, executionCount, hasCount, isRegionEntry, isGapRegion]
# We only emit executable, non-gap lines and aggregate by max execution count
# per file+line.
jq -r --arg repo_prefix "$repo_prefix" '
  .data[]?.files[]?
  | select(.filename | startswith($repo_prefix))
  | .filename as $file
  | .segments[]?
  | select((.[3] == true) and (.[5] == false))
  | [$file, (.[0] | tostring), (.[2] | tostring)]
  | @tsv
' "$json_path" > "$tmp_lines"

awk -F '\t' '
BEGIN { OFS="\t" }
{
  key = $1 "\t" $2
  count = $3 + 0
  if (!(key in max_count) || count > max_count[key]) {
    max_count[key] = count
    file_of[key] = $1
    line_of[key] = $2
  }
}
END {
  for (key in max_count) {
    covered = (max_count[key] > 0 ? "true" : "false")
    print file_of[key], line_of[key], covered
  }
}
' "$tmp_lines" | sort -t $'\t' -k1,1 -k2,2n > "$tmp_agg"

awk -F '\t' -v repo_root="$repo_root" '
function xml_escape(path) {
  gsub(/&/, "\\&amp;", path)
  gsub(/</, "\\&lt;", path)
  gsub(/>/, "\\&gt;", path)
  gsub(/"/, "\\&quot;", path)
  return path
}

BEGIN {
  print "<?xml version=\"1.0\" encoding=\"UTF-8\"?>"
  print "<coverage version=\"1\">"
  current_file = ""
}

{
  file = $1
  line_no = $2
  covered = $3

  if (index(file, repo_root "/") == 1) {
    file = substr(file, length(repo_root) + 2)
  }

  if (file != current_file) {
    if (current_file != "") {
      print "  </file>"
    }
    current_file = file
    print "  <file path=\"" xml_escape(file) "\">"
  }

  printf "    <lineToCover lineNumber=\"%s\" covered=\"%s\"/>\n", line_no, covered
}

END {
  if (current_file != "") {
    print "  </file>"
  }
  print "</coverage>"
}
' "$tmp_agg" > "$output_xml"
