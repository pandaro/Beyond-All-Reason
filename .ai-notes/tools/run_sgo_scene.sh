#!/usr/bin/env bash
# The test bench of SGO: runs a scene of sgo_scene_gadget.lua REPS times, one game at a time, on the code of a commit,
# and summarizes them with sgo_scene.py. A game waits while another engine runs on the machine (spring or
# spring-headless, of anyone) or less than FREE_GB of memory is available (default 10): a game takes 5-6 GB.
#
# Usage: .ai-notes/tools/run_sgo_scene.sh [-j ignored] <scene> <reps> [<commit>]
#   scene   muro, caccia, bombe, attacco, gittata, gittata2, costruzione (see the gadget)
#   reps    how many times (10 for a measure)
#   commit  the code that plays (default HEAD of this repository)
#   -j      ignored: one game at a time
# The games run on a worktree of the commit (BENCH_DIR/bench/BAR.sdd, detached, checked out again for every run, with
# DebugGM.BLACKBOX on and the gadget copied in): the working tree of the repository is never touched. Every game has a
# write dir of its own whose games/ holds only that worktree.
# Environment: ENGINE_DIR (default: the newest under ~/.spring/engine), BENCH_DIR (default ~/.spring/sgo-bench),
#   SGO_PROFILE not empty: profile.lua on in the worktree (its lines "[SGO profile]" in the infologs),
#   SGO_ROAD the road of the opening of every SGO (Openings.FORCE_ROAD in the worktree); the scene costruzione has road
#   1 unless SGO_ROAD says another, so that its runs differ by less than the draw of the road,
#   SGO_TASK the label of the run (default the commit): the infologs are kept in
#   ~/.spring/infologs/sgo/scene/<label>_<scene>_<n>.txt
set -u

while getopts "j:" option; do
	case "$option" in
		j) ;;
		*) exit 2 ;;
	esac
done
FREE_GB="${FREE_GB:-10}"
shift $((OPTIND - 1))
if [ "$#" -lt 2 ] || [ "$#" -gt 3 ]; then
	echo "usage: $0 [-j ignored] <scene> <reps> [<commit>]" >&2
	exit 2
fi
SCENE="$1"
REPS="$2"
TOOLS="$(cd "$(dirname "$0")" && pwd)"
REPO="$(git -C "$TOOLS" rev-parse --show-toplevel)"
COMMIT="$(git -C "$REPO" rev-parse --short=10 "${3:-HEAD}")" || exit 2
SPRING_HOME="${SPRING_HOME:-$HOME/.spring}"
ENGINE_DIR="${ENGINE_DIR:-$(ls -d "$SPRING_HOME"/engine/*/ | sort | tail -n 1)}"
BENCH_DIR="${BENCH_DIR:-$SPRING_HOME/sgo-bench}"
BENCH="$BENCH_DIR/bench/BAR.sdd"
LABEL="${SGO_TASK:-$COMMIT}"
ARCHIVE="$SPRING_HOME/infologs/sgo/scene"
LOCK="$BENCH_DIR/bench.lock"

mkdir -p "$BENCH_DIR" "$ARCHIVE"
exec 9> "$LOCK"
if ! flock -n 9; then
	echo "another run of the bench is going on ($LOCK)" >&2
	exit 2
fi

# the worktree of the commit, with the black box on and the gadget in
if [ ! -e "$BENCH/.git" ]; then
	git -C "$REPO" worktree add --detach "$BENCH" "$COMMIT" > /dev/null 2>&1 || {
		echo "cannot make the worktree $BENCH" >&2
		exit 2
	}
fi
git -C "$BENCH" checkout -q -f --detach "$COMMIT" || exit 2
sed -i 's/^DebugGM.BLACKBOX = false/DebugGM.BLACKBOX = true/' "$BENCH/luarules/gadgets/ai/SGO/debug_gm.lua"
grep -q '^DebugGM.BLACKBOX = true' "$BENCH/luarules/gadgets/ai/SGO/debug_gm.lua" || {
	echo "the black box is not on in $BENCH" >&2
	exit 2
}
ROAD="${SGO_ROAD:-}"
if [ -z "$ROAD" ] && [ "$SCENE" = "costruzione" ]; then
	ROAD=1
fi
if [ -n "$ROAD" ]; then
	OPENINGS="$BENCH/luarules/gadgets/ai/SGO/openings.lua"
	sed -i "s/^\tFORCE_ROAD = {},/\tFORCE_ROAD = setmetatable({}, { __index = function() return $ROAD end }),/" "$OPENINGS"
	grep -q "FORCE_ROAD = setmetatable" "$OPENINGS" || {
		echo "the road is not forced in $BENCH" >&2
		exit 2
	}
fi
if [ -n "${SGO_PROFILE:-}" ]; then
	sed -i 's/^local PROFILE = false/local PROFILE = true/' "$BENCH/luarules/gadgets/ai/SGO/profile.lua"
	grep -q '^local PROFILE = true' "$BENCH/luarules/gadgets/ai/SGO/profile.lua" || {
		echo "the profile is not on in $BENCH" >&2
		exit 2
	}
fi
cp "$TOOLS/sgo_scene_gadget.lua" "$BENCH/luarules/gadgets/dbg_sgo_scene.lua"

run_one() {
	local n="$1"
	local dir="$BENCH_DIR/wd-$SCENE-$n"
	rm -rf "$dir"
	mkdir -p "$dir/games"
	for link in maps packages pool rapid; do
		if [ -e "$SPRING_HOME/$link" ]; then
			ln -s "$SPRING_HOME/$link" "$dir/$link"
		fi
	done
	ln -s "$BENCH" "$dir/games/BAR.sdd"
	cp "$REPO/tools/headless_testing/springsettings.cfg" "$dir/springsettings.cfg"
	sed -i '/^ShardMemStats/d' "$dir/springsettings.cfg"
	sed -e "s|@SCENE@|$SCENE|" -e "s|@QUIT_FRAME@|19800|" "$TOOLS/startscripts/x_sgo_scene.txt" > "$dir/start.txt"
	"$ENGINE_DIR/spring-headless" --isolation --write-dir "$dir" "$dir/start.txt" > "$dir/console.txt" 2>&1
	cp "$dir/infolog.txt" "$ARCHIVE/${LABEL}_${SCENE}_$n.txt" 2> /dev/null
}

# no other engine on the machine, and FREE_GB of memory available
wait_free() {
	while pgrep -x 'spring|spring-headless' > /dev/null \
		|| [ "$(awk '/^MemAvailable:/ {print int($2 / 1048576)}' /proc/meminfo)" -lt "$FREE_GB" ]; do
		sleep 10
	done
}

started=$(date +%s)
for n in $(seq 1 "$REPS"); do
	wait_free
	run_one "$n"
done
echo "scene $SCENE, $REPS runs of $COMMIT in $(($(date +%s) - started)) s; infologs in $ARCHIVE/${LABEL}_${SCENE}_*.txt"
python3 "$TOOLS/sgo_scene.py" "$ARCHIVE/${LABEL}_${SCENE}"_*.txt
