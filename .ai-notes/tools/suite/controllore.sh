#!/usr/bin/env bash
# The controller of the suite, in the tmux window "controllore" (started by `suite via`): every PERIOD seconds
# (default 900) a session of Claude Code with Haiku, with the fixed prompt of controllore.md, reads `suite controllo`
# and relaunches the suite if it died without a written reason (`suite rilancia`): the only two commands it can run
# (no code, no queue, no files). Its answer is the day's note: this script files it with `suite nota -` in
# ~/.spring/sgo-suite/note/. It stops after the check that finds the suite stopped with a written reason.
# Its output: controllore.log.
# Usage: controllore.sh [PERIOD]
PERIOD="${1:-900}"
DIR="$(dirname "$(readlink -f "$0")")"
SUITE_DIR="$HOME/.spring/sgo-suite"
export PATH="$HOME/.local/bin:$PATH"
LOG="$SUITE_DIR/controllore.log"
cd "$SUITE_DIR" || exit 1
echo "$(date '+%F %T') controllore avviato, un controllo ogni $PERIOD s" >> "$LOG"
while true; do
	sleep "$PERIOD"
	echo "$(date '+%F %T') controllo" >> "$LOG"
	answer="$(claude -p --model haiku --tools Bash \
		--allowedTools "Bash(suite controllo)" "Bash(suite rilancia)" \
		--permission-mode dontAsk --no-session-persistence --max-budget-usd 0.5 \
		"$(cat "$DIR/controllore.md")" 2>> "$LOG")"
	status=$?
	printf '%s\n' "$answer" >> "$LOG"
	echo "$(date '+%F %T') uscita del controllo: $status" >> "$LOG"
	if [ -n "$answer" ]; then
		printf '%s\n' "$answer" | suite nota - > /dev/null
	else
		suite nota "controllo senza risposta del controllore (uscita $status): vedi controllore.log" > /dev/null
	fi
	suite vivo > /dev/null
	if [ "$?" -eq 2 ]; then
		echo "$(date '+%F %T') la suite è ferma con un motivo scritto: il controllore smette" >> "$LOG"
		break
	fi
done
