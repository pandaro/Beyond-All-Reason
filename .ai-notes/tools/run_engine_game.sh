#!/usr/bin/env bash
# Runs a headless game with AI teams for at most a number of game minutes. While it runs, prints the lines that
# matter as they arrive: the control gadget's report ([SHARD-GAME]), the loader's lines ([AI Loader], Shard relay,
# [Shard debug], [Shard unit], [Shard stats], [Shard timer]) and errors; at the end, a summary. The timestamp of a
# line is dropped, its frame is kept. Colours only on a terminal: debug and unit lines yellow, timer lines cyan,
# errors red. Ctrl+C stops the engine and still prints the summary. A game that ends before the time limit
# (deathmode=com) quits by itself. The IsPathOnSpinningDisk warnings are not counted as errors.
#
# Usage: .ai-notes/tools/run_engine_game.sh [-T] [-a] [-g REGEX] <startscript> <minutes>
#   -T        do not print the [Shard timer] lines (the summary still counts them)
#   -a        print every line of the engine, unfiltered (-T still applies)
#   -g REGEX  also print the lines that match this regex (awk syntax), added to the usual filter
#   The startscript (see .ai-notes/tools/startscripts/) has @QUIT_FRAME@ where the game must end, in debugcommands.
# Environment: ENGINE_DIR, WRITE_DIR as in run_engine_tests.sh (default write dir: ${TMPDIR:-/tmp}/shard-engine-game).
#   SGO_TASK  the task of the trial (for example T77, default "prova"): at the end a copy of the infolog is kept in
#             ~/.spring/infologs/sgo/<task>_<startscript>_<date-time>.txt (INFOLOG_ARCHIVE changes the folder)
# The loader's memory lines and timer lines have their switches in the code (loader/memstats.lua, loader/timers.lua).
set -u

usage() {
	echo "usage: $0 [-T] [-a] [-g REGEX] <startscript> <minutes>" >&2
	exit 2
}
NO_TIMERS=0
SHOW_ALL=0
EXTRA_REGEX=""
while getopts "Tag:" option; do
	case "$option" in
		T) NO_TIMERS=1 ;;
		a) SHOW_ALL=1 ;;
		g) EXTRA_REGEX="$OPTARG" ;;
		*) usage ;;
	esac
done
shift $((OPTIND - 1))
if [ "$#" -ne 2 ]; then
	usage
fi
STARTSCRIPT="$1"
MINUTES="$2"

REPO="$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"
SPRING_HOME="${SPRING_HOME:-$HOME/.spring}"
ENGINE_DIR="${ENGINE_DIR:-$(ls -d "$SPRING_HOME"/engine/*/ | sort | tail -n 1)}"
GADGET_SOURCE="$REPO/.ai-notes/tools/engine_game_gadget.lua"
GADGET="$REPO/luarules/gadgets/dbg_shard_engine_game.lua"
END_FRAME=$((MINUTES * 1800))
QUIT_FRAME=$((END_FRAME + 30))

TEMP_WRITE_DIR=0
if [ -z "${WRITE_DIR:-}" ]; then
	TEMP_WRITE_DIR=1
	WRITE_DIR="${TMPDIR:-/tmp}/shard-engine-game"
	mkdir -p "$WRITE_DIR"
	for link in games maps packages pool rapid; do
		if [ -e "$SPRING_HOME/$link" ] && [ ! -e "$WRITE_DIR/$link" ]; then
			ln -s "$SPRING_HOME/$link" "$WRITE_DIR/$link"
		fi
	done
	if [ ! -e "$WRITE_DIR/springsettings.cfg" ]; then
		cp "$REPO/tools/headless_testing/springsettings.cfg" "$WRITE_DIR/springsettings.cfg"
	fi
fi

# ShardMemStats in springsettings.cfg is no longer read
if [ "$TEMP_WRITE_DIR" = "1" ]; then
	sed -i '/^ShardMemStats/d' "$WRITE_DIR/springsettings.cfg"
fi

if [ -e "$GADGET" ]; then
	echo "$GADGET already exists: remove it first" >&2
	exit 2
fi

engine_pid=""
interrupted=0
cleanup() {
	if [ -n "$engine_pid" ] && kill -0 "$engine_pid" 2>/dev/null; then
		kill "$engine_pid"
	fi
	rm -f "$GADGET"
}
# background processes of a script ignore SIGINT: only this shell gets Ctrl+C
on_interrupt() {
	interrupted=1
	if [ -n "$engine_pid" ] && kill -0 "$engine_pid" 2>/dev/null; then
		kill "$engine_pid"
		for _ in $(seq 100); do
			kill -0 "$engine_pid" 2>/dev/null || return
			sleep 0.1
		done
		kill -KILL "$engine_pid" 2>/dev/null
	fi
}
trap cleanup EXIT
trap on_interrupt INT TERM

sed "s|^local END_FRAME = .*|local END_FRAME = $END_FRAME|" "$GADGET_SOURCE" > "$GADGET"
sed "s|@QUIT_FRAME@|$QUIT_FRAME|" "$STARTSCRIPT" > "$WRITE_DIR/game_startscript.txt"

COLOR=0
if [ -t 1 ]; then
	COLOR=1
fi
AWK=(awk)
# mawk waits for a full buffer on a pipe unless told otherwise
if awk -W version 2>&1 < /dev/null | grep -q mawk; then
	AWK=(mawk -W interactive)
fi

# A line without a timestamp continues the one before (a traceback): it is printed, in the same colour, if that was.
follow() {
	EXTRA_REGEX="$EXTRA_REGEX" "${AWK[@]}" -v no_timers="$NO_TIMERS" -v show_all="$SHOW_ALL" -v color="$COLOR" '
	BEGIN { extra = ENVIRON["EXTRA_REGEX"] }
	{
		if ($0 !~ /^\[t=/) {
			if (shown) { print paint $0 reset; fflush() }
			next
		}
		sub(/^\[t=[^]]*\]/, "")
		text = $0
		sub(/^\[f=[^]]*\] /, "", text)
		timer = index(text, "[Shard timer] ") > 0
		failure = text ~ /[Ee]rror/ && text !~ /setfenv: cannot change this environment|IsPathOnSpinningDisk/
		matters = text ~ /\[SHARD-GAME\]|\[AI Loader\]|\[Shard (debug|unit|stats|timer)\]|Shard relay|Shard AI (un)?sync gadget|Shard memory record/
		shown = show_all || matters || failure || (extra != "" && text ~ extra)
		if (timer && no_timers) shown = 0
		if (!shown) next
		paint = ""
		if (color) {
			if (text ~ /\[Shard (debug|unit)\]/) paint = "\033[33m"
			else if (timer) paint = "\033[36m"
			else if (failure) paint = "\033[31m"
		}
		reset = paint == "" ? "" : "\033[0m"
		print paint $0 reset
		fflush()
	}'
}

CONSOLE="$WRITE_DIR/engine_game_console.txt"
: > "$CONSOLE"
INFOLOG_ARCHIVE="${INFOLOG_ARCHIVE:-$SPRING_HOME/infologs/sgo}"
ARCHIVED="$INFOLOG_ARCHIVE/${SGO_TASK:-prova}_$(basename "$STARTSCRIPT" .txt)_$(date +%Y-%m-%d_%H-%M-%S).txt"
# the infolog is not deleted: the engine rewrites it, and one older than the start is not this game's
marker="$WRITE_DIR/.engine_game_started"
touch "$marker"
# one engine at a time on the machine (a game takes 5-6 GB): wait while a spring or spring-headless runs, of anyone, or
# less than FREE_GB of memory is available (default 10)
while pgrep -x 'spring|spring-headless' > /dev/null \
	|| [ "$(awk '/^MemAvailable:/ {print int($2 / 1048576)}' /proc/meminfo)" -lt "${FREE_GB:-10}" ]; do
	sleep 10
done
started=$(date +%s)
stdbuf -oL -eL "$ENGINE_DIR/spring-headless" --isolation --write-dir "$WRITE_DIR" "$WRITE_DIR/game_startscript.txt" \
	> "$CONSOLE" 2>&1 &
engine_pid=$!
tail -n +1 -s 0.2 -f --pid="$engine_pid" "$CONSOLE" | follow &
follower_pid=$!

# a trapped signal makes wait return early: wait again until the process is gone
status=0
while true; do
	wait "$engine_pid"
	status=$?
	kill -0 "$engine_pid" 2>/dev/null || break
done
while kill -0 "$follower_pid" 2>/dev/null; do
	wait "$follower_pid"
done
duration=$(($(date +%s) - started))
cleanup

INFOLOG="$WRITE_DIR/infolog.txt"
if [ ! -f "$INFOLOG" ] || [ "$marker" -nt "$INFOLOG" ]; then
	echo "engine exit status: $status after $duration s; no infolog of this game, see $CONSOLE"
	exit 1
fi
mkdir -p "$INFOLOG_ARCHIVE"
if ! cp "$INFOLOG" "$ARCHIVED"; then
	ARCHIVED="(copy failed)"
fi
lines() {
	grep -E "$1" "$INFOLOG" | sed -E 's/^\[t=[^]]*\]\[f=[^]]*\] //'
}
count() {
	grep -c -E "$1" "$INFOLOG"
}

echo
echo "===== summary ====="
note=""
if [ "$interrupted" = "1" ]; then
	note=" (interrupted)"
fi
echo "engine exit status: $status$note after $duration s; infolog: $INFOLOG"

echo "--- lines per prefix"
for prefix in "[SHARD-GAME]" "[AI Loader]" "[Shard debug]" "[Shard unit]" "[Shard stats]" "[Shard timer]" \
	"[Shard timer summary]" "Shard relay"; do
	printf '%-22s %s\n' "$prefix" "$(grep -c -F -- "$prefix" "$INFOLOG")"
done
printf '%-22s %s\n' "error lines" "$(grep -E '[Ee]rror' "$INFOLOG" | grep -c -v -E 'setfenv: cannot change this environment|IsPathOnSpinningDisk')"
lines "Shard relay"

echo "--- [AI Loader] errors"
if [ "$(count '\[AI Loader\] errors in this game')" -gt 0 ]; then
	lines '\[AI Loader\]' | sed -n '/errors in this game/,$p' | grep -E 'errors in this game|: [0-9]+ times, frames '
else
	echo "no error summary; [AI Loader] error lines: $(count '\[AI Loader\] error in ')"
fi

echo "--- timers"
if [ "$(count '\[Shard timer summary\]')" -gt 0 ]; then
	lines '\[Shard timer summary\]'
else
	echo "no timer summary; [Shard timer] lines: $(count '\[Shard timer\] ')"
fi

echo "--- last [Shard stats] line of every team"
lines '\[Shard stats\] f=' | awk '
	match($0, /team=[0-9]+/) { last[substr($0, RSTART + 5, RLENGTH - 5) + 0] = $0 }
	END { for (team = 0; team < 256; team++) if (team in last) print last[team] }'

echo "--- result"
over=$(lines '\[SHARD-GAME\] GAME OVER ' | head -n 1)
if [ -z "$over" ]; then
	if [ "$interrupted" = "1" ]; then
		echo "no winner: interrupted"
	elif [ "$(count '\[SHARD-GAME\] SUMMARY ')" -gt 0 ]; then
		echo "no winner within the time limit of $MINUTES minutes"
	else
		echo "no winner: the engine stopped before the time limit"
	fi
else
	minute=$(echo "$over" | sed -E 's/.* minute ([0-9.]+) .*/\1/')
	winners=$(echo "$over" | sed -E 's/.*winning ally teams: ?//')
	if [ -z "$winners" ]; then
		echo "game over at minute $minute with no winning ally team"
	fi
	for ally in $winners; do
		names=$(lines '\[Shard stats\] f=' | sed -nE "s/.* team=([0-9]+) ally=$ally ai=([^ ]+) .*/team \1 \2/p" |
			sort -u -k2n | paste -s -d, - | sed 's/,/, /g')
		echo "winner: ally team $ally (${names:-teams unknown}) at minute $minute"
	done
fi
echo "--- infolog kept in $ARCHIVED"
