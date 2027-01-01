#!/bin/zsh
# Checks the game: runs the tests that need no window, a few at a time, each with its own settings (docs/tests.md).
# Prints one line per test, then what went wrong. Exit code: 0 if all is well, 1 otherwise.
# Usage: tools/test.sh [JOBS] [TEST…]   4 at a time by default; without a name, all of them. Example: tools/test.sh 2 fuel packs
# Variables: GODOT, path of the Godot program; LIMIT, longest time given to a test (300 s).
ROOT=${0:A:h:h}
GODOT=${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}
LIMIT=${LIMIT:-300}
# One test per line: variables, name of the script, arguments. FPS is not for the game but for --fixed-fps.
# The longest ones come first, so that they do not end up running alone.
TESTS=(
	'route 0 12'
	'route 12 21'
	'TRAFFIC=0 PASSERS_BY=0 road_surface'
	'route 5 8.7 galibier'
	'route 0 6 granon'
	'route 6 11.6 granon'
	'race lautaret 2 5 0.5'
	'memory'
	'two_players_road 76.4 1.4 60'
	'TRAFFIC=2 FUEL=1 two_players'
	'TRAFFIC=2 FUEL=1 PART=two race_menu'
	'TRAFFIC=2 FUEL=1 PART=alone race_menu'
	'TRAFFIC=0 PASSERS_BY=0 clear_road 98 115.5'
	'TRAFFIC=0 close_opponents fast'
	'TRAFFIC=0 close_opponents slow'
	'TRAFFIC=0 PART=elimination race_kinds'
	'TRAFFIC=0 PART=out race_kinds'
	'TRAFFIC=0 PART=clock race_kinds'
	'TRAFFIC=0 PART=two race_kinds'
	'TRAFFIC=0 PART=places race_kinds'
	'FPS=120 measures'
	'TRAFFIC=2 assisted_driving 57 1 120'
	'TRAFFIC=2 traffic 12 107.6 109.6'
	'TRAFFIC=0 bridges 4.46 23.09 47.29 69.32 106.78 106.925 107.63'
	'TRAFFIC=0 guardrails 4.46R 4.58L 4.767L 4.9R 5.65L 7.24L 7.91R 8.04L 57.5L 60.25L 62.3L 68.2R 78.5R 86.0R 90.75L 99.7R'
	'TRAFFIC=0 waterfalls'
	'TRAFFIC=0 ski_lifts'
	'TRAFFIC=0 ski_runs'
	'TRAFFIC=1 microlight'
	'TRAFFIC=0 PASSERS_BY=2 HOUR=11 passers_by'
	'TRAFFIC=2 PASSERS_BY=2 HOUR=11 people_and_cars'
	'way_back'
	'TRAFFIC=2 FUEL=1 towing'
	'TRAFFIC=2 fuel_delivery'
	'TRAFFIC=0 DAMAGE=2 FUEL=1 damage'
	'TRAFFIC=0 FUEL=1 logbook'
	'TRAFFIC=0 garages 0,1,2,3'
	'TRAFFIC=0 garages 4,5,6,7'
	'TRAFFIC=0 garages 8,9,10'
	'FUEL=2 fuel'
	'TRAFFIC=2 CAR=0 impacts 92'
	'turn_signals'
	'FPS=120 reversing'
	'SEASON=2 TRAFFIC=0 snow'
	'TRAFFIC=0 weather'
	'steering_wheel'
	'menus -'
	'TRAFFIC=2 PASSERS_BY=2 HOUR=9 departure'
	'TRAFFIC=0 PASSERS_BY=0 chalet'
	'TRAFFIC=0 PASSERS_BY=0 voyage'
	'TRAFFIC=0 PASSERS_BY=0 family_photos'
	'packs'
	'TRAFFIC=1 first_start -'
	'TRAFFIC=0 picture_trial'
	'TRAFFIC=0 PASSERS_BY=0 tile_shapes'
	'TRAFFIC=0 PASSERS_BY=0 mouse_pointer'
	'TRAFFIC=0 windscreen'
	'TRAFFIC=0 storm'
	'TRAFFIC=0 live_weather'
	'starting_grid'
	'saved_settings'
	'camera -'
	'TRAFFIC=0 half_screen_texts'
	'TRAFFIC=3 closures'
	'TRAFFIC=0 side_road galibier'
	'TRAFFIC=0 side_road granon'
	'TRAFFIC=0 old_town'
	'TRAFFIC=0 PASSERS_BY=0 briancon'
	'TRAFFIC=0 radio'
	'TRAFFIC=1 SEASON=2 HOUR=9 buses'
	'TRAFFIC=0 SEASON=0 gardens'
	'TRAFFIC=2 horn 92'
	'cockpit -'
	'TRAFFIC=2 looks -'
	'languages'
)

# Name of the script of a line of the table.
script_of() { local word; for word in ${=1}; do [[ $word == *=* ]] || { print -r -- $word; return; }; done; }

# Runs one line of the table and prints its result. A script that does not even start leaves with 0, and one that waits
# for ever is stopped: only the last line of a test says that it went to its end.
run_test() {
	local line=$1 name=$(script_of $1) fps=60 variables=() word start=$SECONDS
	local log="$LOGS/${${line// /_}//\//-}.txt"
	for word in ${=line%%$name*}; do [[ $word == FPS=* ]] && fps=${word#FPS=} || variables+=$word; done
	env GAME_TEST=1 $variables perl -e 'alarm shift; exec @ARGV' $LIMIT "$GODOT" --headless --audio-driver Dummy --fixed-fps $fps \
		--path "$ROOT/godot" --log-file "$log.engine" --script res://tests/$name.gd -- ${=line#*$name} > "$log" 2>&1
	local code=$? checks=$(grep -ac '^  ok ' "$log") verdict=ok
	[[ $code == 0 ]] && grep -aq '^[A-Z ]*: all good$' "$log" || verdict=FAILED
	printf '%-7s %-45s %3d checks %4d s\n' $verdict "$line" $checks $((SECONDS - start))
	[[ $verdict == ok ]] && return
	(( code == 142 )) && print "          stopped after $LIMIT s"
	grep -a -A1 'FAILED\|SCRIPT ERROR\|TO BE CORRECTED\|^RESULT\|^END' "$log" | grep -av '^--$\|^  ok ' | cut -c1-250 | sed 's/^ */          /'
	print "          everything it said: $log"
	return 1
}

if [[ $1 == --one ]]; then  # started by xargs, below
	run_test $2
	exit
fi
JOBS=4
[[ $1 == <-> ]] && { JOBS=$1; shift; }
CHOSEN=()
for line in $TESTS; do (( $# == 0 || ${@[(Ie)$(script_of $line)]} )) && CHOSEN+=$line; done
(( $#CHOSEN )) || { print "No such test. There are: $(for line in $TESTS; do script_of $line; done | sort -u | tr '\n' ' ')"; exit 1; }
LOGS=$(mktemp -d "${TMPDIR:-/tmp}/project-valley.XXXXXXXX") || exit 1
export LOGS GODOT LIMIT
if ! print -rN -- $CHOSEN | xargs -0 -n 1 -P $JOBS "${0:A}" --one; then
	print "Something failed ($#CHOSEN tests in $SECONDS s). See $LOGS"
	exit 1
fi

# Keep both logs for a failed run. Successful runs only need the summary.
rm -f -- "$LOGS"/*.txt(N.) "$LOGS"/*.txt.engine(N.)
rmdir -- "$LOGS"
print "All good: $#CHOSEN tests in $SECONDS s."
