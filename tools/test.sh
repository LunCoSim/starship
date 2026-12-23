#!/bin/sh
# Validate the twin, then fly every verification case, JOBS at a time (default 3):
#   LUNCOSIM=/path/to/luncosim tools/test.sh [part of a scene's name]
# The same cases as `luncosim test-twin --twin .`, side by side. Logs: $OUT.
cd "$(dirname "$0")/.."; sim=${LUNCOSIM:-luncosim}; export sim
OUT=${OUT:-$(mktemp -d)}; export OUT; mkdir -p "$OUT"
"$sim" --validate . > "$OUT/validate.log" 2>&1 || { grep -v '^OK\|INFO' "$OUT/validate.log"; echo "FAIL validation"; exit 1; }
echo "PASS validation"
python3 - "${1:-}" <<'P' | xargs -P "${JOBS:-3}" -n 2 sh -c '
  timeout 110 "$sim" test --scene "$2" --verification "$1" > "$OUT/${1#*::}.log" 2>&1; code=$?
  [ $code = 0 ] && echo "PASS $1" || echo "FAIL $1 (exit $code)"
  grep -o "CATCH: burn.*\|SHIP MISS: missed.*" "$OUT/${1#*::}.log" | head -1 | sed "s/^/     /"
  exit $code' sh
import sys, tomllib
for c in tomllib.load(open("twin.toml", "rb"))["verification"]["cases"]:
    if sys.argv[1] in c["scene"]: print(c["name"], c["scene"])
P
code=$?; echo "Logs: $OUT"; [ $code = 0 ]
