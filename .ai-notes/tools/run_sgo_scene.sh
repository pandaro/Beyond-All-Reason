#!/usr/bin/env bash
# The test bench of SGO: runs a scene of sgo_scene_gadget.lua REPS times, one game at a time, on the code of a commit,
# and summarizes them with sgo_scene.py. A game waits while another engine runs on the machine (spring or
# spring-headless, of anyone) or less than FREE_GB of memory is available (default 10): a game takes 5-6 GB.
#
# Usage: .ai-notes/tools/run_sgo_scene.sh [-j ignored] <scene> <reps> [<commit>]
#   scene   muro, caccia, bombe, attacco, gittata, gittata2, costruzione, metallo (see the gadget)
#   reps    how many times (10 for a measure)
#   commit  the code that plays (default HEAD of this repository)
#   -j      ignored: one game at a time
# The games run on the clone of the suite (~/.spring/sgo-suite/giochi/games/BAR.sdd), fetched from this repository and
# checked out at the commit, with DebugGM.BLACKBOX on and the gadget copied in, all undone at the end: the working tree
# of the repository is never touched and no engine sees it. The clone is taken with a lock (giochi/clone.lock) for
# the whole run: a game of the suite in progress finishes first, and the suite waits for the scene. Every game has a
# write dir of its own whose games/ holds only the clone. `suite scena <scene> [reps] [commit]` runs this script.
# Environment: ENGINE_DIR (default: the newest under ~/.spring/engine), SGO_GAME_DIR (default: the clone above),
#   SCENE_DIR (the write dirs, default ~/.spring/sgo-suite/scene),
#   SGO_PROFILE not empty: profile.lua on in the clone (its lines "[SGO profile]" in the infologs),
#   SGO_ROAD the road of the opening of every SGO (Openings.FORCE_ROAD in the clone); the scenes costruzione and
#   metallo have road 1 unless SGO_ROAD says another, so that its runs differ by less than the draw of the road,
#   SGO_MAP the map of the games (default Comet Catcher Remake 1.8; for the scene metallo, METAL_MAP below),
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
BENCH="${SGO_GAME_DIR:-$SPRING_HOME/sgo-suite/giochi/games/BAR.sdd}"
SCENE_DIR="${SCENE_DIR:-$SPRING_HOME/sgo-suite/scene}"
LABEL="${SGO_TASK:-$COMMIT}"
ARCHIVE="$SPRING_HOME/infologs/sgo/scene"
LOCK="$(dirname "$BENCH")/../clone.lock"
METAL_MAP="Asteroid_Mines_V3" #the metal map of the scene metallo
MAP="${SGO_MAP:-}"
if [ -z "$MAP" ] && [ "$SCENE" = "metallo" ]; then
	MAP="$METAL_MAP"
fi

if [ ! -e "$BENCH/.git" ]; then
	echo "the clone $BENCH is not there: git clone $REPO $BENCH" >&2
	exit 2
fi
mkdir -p "$SCENE_DIR" "$ARCHIVE"
exec 9> "$LOCK"
if ! flock -n 9; then
	echo "the clone is busy (a game of the suite, or another scene): waiting"
	flock 9
fi

# the clone at the commit, with the black box on and the gadget in; undone at the end
restore() {
	git -C "$BENCH" checkout -q -f
	git -C "$BENCH" clean -fdq -- luarules
}
trap restore EXIT
git -C "$BENCH" remote | grep -qx vero || git -C "$BENCH" remote add vero "$REPO"
git -C "$BENCH" fetch -q vero || exit 2
SHA="$(git -C "$REPO" rev-parse "$COMMIT")"
git -C "$BENCH" checkout -q -f --detach "$SHA" || exit 2
git -C "$BENCH" clean -fdq -- luarules
sed -i 's/^DebugGM.BLACKBOX = false/DebugGM.BLACKBOX = true/' "$BENCH/luarules/gadgets/ai/SGO/debug_gm.lua"
grep -q '^DebugGM.BLACKBOX = true' "$BENCH/luarules/gadgets/ai/SGO/debug_gm.lua" || {
	echo "the black box is not on in $BENCH" >&2
	exit 2
}
ROAD="${SGO_ROAD:-}"
if [ -z "$ROAD" ] && { [ "$SCENE" = "costruzione" ] || [ "$SCENE" = "metallo" ]; }; then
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
	local dir="$SCENE_DIR/wd-$SCENE-$n"
	rm -rf "$dir"
	mkdir -p "$dir/games"
	for link in maps packages pool rapid; do
		if [ -e "$SPRING_HOME/$link" ]; then
			ln -s "$SPRING_HOME/$link" "$dir/$link"
		fi
	done
	ln -s "$BENCH" "$dir/games/BAR.sdd"
	cp "$BENCH/tools/headless_testing/springsettings.cfg" "$dir/springsettings.cfg"
	sed -i '/^ShardMemStats/d' "$dir/springsettings.cfg"
	sed -e "s|@SCENE@|$SCENE|" -e "s|@QUIT_FRAME@|19800|" "$TOOLS/startscripts/x_sgo_scene.txt" > "$dir/start.txt"
	if [ -n "$MAP" ]; then
		sed -i "s|^\tMapName=.*;|\tMapName=$MAP;|" "$dir/start.txt"
	fi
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
