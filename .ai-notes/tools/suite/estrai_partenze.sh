#!/usr/bin/env bash
# Extracts from every map archive in ~/.spring/maps the files that declare start positions:
# mapinfo.lua, mapconfig/map_startboxes.lua, luarules/configs/ffa_startpoints.lua.
# Output: ~/.spring/sgo-suite/partenze/<archive>/ and one archive ~/.spring/sgo-suite/partenze.tar.gz
set -u
MAPS="${MAPS:-$HOME/.spring/maps}"
OUT="$HOME/.spring/sgo-suite/partenze"
command -v 7z >/dev/null || { echo "serve 7z (sudo apt install p7zip-full)"; exit 1; }
rm -rf "$OUT"; mkdir -p "$OUT"
n=0; vuote=0
for f in "$MAPS"/*.sd7 "$MAPS"/*.sdz; do
	[ -e "$f" ] || continue
	base=$(basename "$f"); base="${base%.*}"
	7z e -y -ssc- -o"$OUT/$base" "$f" mapinfo.lua map_startboxes.lua ffa_startpoints.lua -r >/dev/null 2>&1
	n=$((n + 1))
	[ -n "$(ls -A "$OUT/$base" 2>/dev/null)" ] || { vuote=$((vuote + 1)); echo "niente da $base"; }
done
tar -czf "$HOME/.spring/sgo-suite/partenze.tar.gz" -C "$HOME/.spring/sgo-suite" partenze
echo "archivi letti: $n, senza file: $vuote"
ls -l "$HOME/.spring/sgo-suite/partenze.tar.gz"
