#!/usr/bin/env bash
# Runs order_timeout_gadget.lua in a headless game. Environment: ENGINE_DIR, WRITE_DIR as in run_engine_tests.sh.
set -u

REPO="$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"
SPRING_HOME="${SPRING_HOME:-$HOME/.spring}"
ENGINE_DIR="${ENGINE_DIR:-$(ls -d "$SPRING_HOME"/engine/*/ | sort | tail -n 1)}"
GADGET="$REPO/luarules/gadgets/dbg_shard_order_timeout.lua"
WRITE_DIR="${WRITE_DIR:-${TMPDIR:-/tmp}/shard-order-timeout}"
mkdir -p "$WRITE_DIR"
for link in games maps packages pool rapid; do
	if [ -e "$SPRING_HOME/$link" ] && [ ! -e "$WRITE_DIR/$link" ]; then
		ln -s "$SPRING_HOME/$link" "$WRITE_DIR/$link"
	fi
done
[ -e "$WRITE_DIR/springsettings.cfg" ] || cp "$REPO/tools/headless_testing/springsettings.cfg" "$WRITE_DIR/springsettings.cfg"
if [ -e "$GADGET" ]; then
	echo "$GADGET already exists: remove it first" >&2
	exit 2
fi
trap 'rm -f "$GADGET"' EXIT INT TERM
cp "$REPO/.ai-notes/tools/order_timeout_gadget.lua" "$GADGET"
sed '/debugcommands=/d' "$REPO/tools/headless_testing/startscript.txt" > "$WRITE_DIR/startscript.txt"

timeout 600 "$ENGINE_DIR/spring-headless" --isolation --write-dir "$WRITE_DIR" "$WRITE_DIR/startscript.txt" \
	> "$WRITE_DIR/console.txt" 2>&1
echo "engine exit status: $?; infolog: $WRITE_DIR/infolog.txt"
grep -E "\[SHARD-TIMEOUT\]|Shard relay" "$WRITE_DIR/infolog.txt" | sed -E 's/^\[t=[^]]*\]\[f=[^]]*\] //'
grep -q "SHARD-TIMEOUT\], SUMMARY, 0, failed" "$WRITE_DIR/infolog.txt" && echo "RESULT: ok" || { echo "RESULT: FAILED"; exit 1; }
