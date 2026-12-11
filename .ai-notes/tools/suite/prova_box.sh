#!/usr/bin/env bash
# Trial of the night suite: one game from a startscript, headless (CPU and memory measured) or with graphics (to watch).
# Usage: prova_box.sh headless|guarda [minutes] [startscript]
#   headless  spring-headless at max speed, measured with /usr/bin/time -v; stopped after <minutes> real minutes if it hangs
#   guarda    graphic engine at normal speed, you spectate; close the window to stop
# The game runs from ~/.spring/games/BAR.sdd as it is now. Output in ~/.spring/sgo-suite/prova/<mode>_<date-time>/.
set -u
MODE="${1:-headless}"
MINUTES="${2:-15}"
SCRIPT="${3:-$(dirname "$0")/prova_box_atg_8v8.txt}"
SPRING_HOME="$HOME/.spring"
ENGINE_DIR="${ENGINE_DIR:-$(ls -d "$SPRING_HOME"/engine/*/ | sort | tail -n 1)}"
OUT="$SPRING_HOME/sgo-suite/prova/${MODE}_$(date +%Y-%m-%d_%H-%M-%S)"
mkdir -p "$OUT"
for link in games maps packages pool rapid engine; do
	[ -e "$SPRING_HOME/$link" ] && ln -s "$SPRING_HOME/$link" "$OUT/$link"
done
QUIT_FRAME=$((MINUTES * 1800))
if [ "$MODE" = "guarda" ]; then
	cp "$SPRING_HOME/springsettings.cfg" "$OUT/springsettings.cfg"
	sed -e "s/2:setmaxspeed 100|3:setminspeed 100|//" -e "s|@QUIT_FRAME@|$QUIT_FRAME|" "$SCRIPT" > "$OUT/script.txt"
	"$ENGINE_DIR/spring" --isolation --write-dir "$OUT" "$OUT/script.txt"
else
	cp "$SPRING_HOME/games/BAR.sdd/tools/headless_testing/springsettings.cfg" "$OUT/springsettings.cfg"
	sed "s|@QUIT_FRAME@|$QUIT_FRAME|" "$SCRIPT" > "$OUT/script.txt"
	/usr/bin/time -v -o "$OUT/time.txt" timeout $((MINUTES * 60)) "$ENGINE_DIR/spring-headless" --isolation --write-dir "$OUT" "$OUT/script.txt" > "$OUT/console.txt" 2>&1
fi
echo "== output: $OUT"
grep -h -i -E "spawning|start ?box|startpos|\[AI Loader\] error|Error" "$OUT/infolog.txt" 2>/dev/null | head -20
if [ -f "$OUT/time.txt" ]; then
	grep -E "Elapsed|Percent of CPU|Maximum resident" "$OUT/time.txt"
	echo "core: $(nproc), RAM: $(free -g | awk '/Mem:/ {print $2 " GB, libera " $7 " GB"}')"
fi
ls "$OUT"/demos/*.sdfz 2>/dev/null
