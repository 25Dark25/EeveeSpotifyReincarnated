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
M=Sources/EeveeSpotify/Lyrics/Models
mut() { d=$(mktemp -d); cp $M/KaraokeLyricsDto.swift "$d/A.swift"; cp "$M/KaraokeLyricsDto+Translation.swift" "$d/B.swift"
  sed -i '' -E "$3" "$d/$2.swift"
  if [ $2 = A ]; then o=$M/KaraokeLyricsDto.swift; else o="$M/KaraokeLyricsDto+Translation.swift"; fi
  c=""; cmp -s "$o" "$d/$2.swift" && c=" (NOT CHANGED)"
  if swiftc -module-name T "$d/A.swift" "$d/B.swift" $M/LyricsLineDto.swift $M/LyricsTranslationDto.swift Tests/KaraokeTranslation/main.swift -o "$d/t" 2>"$d/e"; then
    r=$("$d/t" 2>&1 | grep -m1 -E "FAIL|passed"); else r="NOT COMPILED $(grep -m1 error "$d/e")"; fi
  echo "MUTANT $1$c: ${r:-NO RESULT}"; }
mut "none" B 's/zzz/zzz/' &
mut "no order by time" B '/^ *\.sorted /d' &
mut "no count check" B 's/, sung\.count == leads\.count//' &
wait
mut "backing vocals count" B 's/!lines\[\$0\]\.isBackground \&\& //' &
mut "marks count" B '/\.filter \{ KaraokeTranslation\.isText/d' &
mut "repeats the line" B 's/, translation\.caseInsensitiveCompare\(original\) != \.orderedSame//' &
wait
mut "not saved" A '/forKey: \.translation\)/d' &
mut "own language" B '/sameLanguage\(song, target\)/d' &
mut "accents" B 's/0x0370/0x0250/' &
wait
[ "$(cat "$L"/? | grep -c 'SUITE PASS')" = "${#all[@]}" ]
