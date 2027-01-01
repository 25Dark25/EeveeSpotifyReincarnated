#!/usr/bin/env bash
# Every suite in 3 shards, then the new test with each protection taken out.
set -uo pipefail
python3 Tests/ResolveConfigurationSnapshot/test.py >/dev/null && echo "SUITE PASS ResolveConfigurationSnapshot" || echo "SUITE FAIL ResolveConfigurationSnapshot"
python3 Tests/NativeLyricsOfflineCache/test.py >/dev/null && echo "SUITE PASS NativeLyricsOfflineCache" || echo "SUITE FAIL NativeLyricsOfflineCache"
all=(Tests/*/main.swift); L=$(mktemp -d)
for s in 0 1 2; do
  list=""; for i in "${!all[@]}"; do [ $((i % 3)) = $s ] && list="$list ${all[$i]}"; done
  SUITES="$list" bash Scripts/ci-shard.sh > "$L/$s" 2>&1 &
done; wait
cat "$L"/? | grep -vE "warning|note:" | grep -E "SUITE|FAIL|error|Fatal|^    " || true
echo "suites ${#all[@]} passed $(cat "$L"/? | grep -c 'SUITE PASS')"
S=Sources/EeveeSpotify/Karaoke/KaraokeScrollHold.swift
mut() { d=$(mktemp -d); sed -E "$2" $S > "$d/A.swift"; c=""; cmp -s $S "$d/A.swift" && c=" (NOT CHANGED)"
  if swiftc -module-name T "$d/A.swift" Tests/KaraokeScrollHold/main.swift -o "$d/t" 2>"$d/e"; then
    r=$("$d/t" 2>&1 | grep -m1 -E "FAIL|passed"); else r="NOT COMPILED $(grep -m1 error "$d/e")"; fi
  echo "MUTANT $1$c: ${r:-NO RESULT}"; }
mut "none" 's/zzz/zzz/' &
mut "no hold" 's/if !isScrolling, now >= heldUntil/if true/' &
mut "no hold while the finger moves" 's/if !isScrolling, now >= heldUntil/if now >= heldUntil/' &
wait
mut "idle reports extend it" 's/if active \|\| isScrolling \{ (.*) \}/\1/' &
mut "no wait after the last move" 's/now \+ Self\.seconds/now/' &
wait
[ "$(cat "$L"/? | grep -c 'SUITE PASS')" = "${#all[@]}" ]
