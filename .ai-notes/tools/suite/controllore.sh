#!/usr/bin/env bash
# The controller of the suite, in the tmux window "controllore" (started by `suite via`). Every PERIOD seconds
# (default 300) this script looks by itself, with `suite sorveglia`: the suite alive and giving signs, the games ending
# with data and no alarm, none left out, memory and disk. Only when something happened (an alarm, a game left out,
# the suite dead or stopped) a session of Claude Code with Haiku, with the fixed prompt of controllore.md, reads
# `suite controllo` and relaunches the suite if it died without a written reason (`suite rilancia`): the only two
# commands it can run (no code, no queue, no files). Its answer is the day's note: this script files it with
# `suite nota -` in ~/.spring/sgo-suite/note/. When the suite stopped with a written reason Haiku is called once more,
# for the last note, and the script stops. Its output: controllore.log.
# Usage: controllore.sh [PERIOD]
PERIOD="${1:-300}"
DIR="$(dirname "$(readlink -f "$0")")"
SUITE_DIR="$HOME/.spring/sgo-suite"
export PATH="$HOME/.local/bin:$PATH"
LOG="$SUITE_DIR/controllore.log"
cd "$SUITE_DIR" || exit 1

haiku() {
	echo "$(date '+%F %T') chiamo Haiku: $1" >> "$LOG"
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
}

echo "$(date '+%F %T') controllore avviato: lo script guarda ogni $PERIOD s, Haiku solo se succede qualcosa" >> "$LOG"
while true; do
	sleep "$PERIOD"
	facts="$(suite sorveglia)"
	seen=$?
	if [ "$seen" -eq 0 ]; then
		echo "$(date '+%F %T') sorveglia: niente di nuovo" >> "$LOG"
		continue
	fi
	echo "$(date '+%F %T') sorveglia: $(printf '%s' "$facts" | tr '\n' ';')" >> "$LOG"
	if [ "$seen" -eq 2 ]; then
		haiku "la suite è ferma con un motivo scritto: l'ultima nota"
		echo "$(date '+%F %T') la suite è ferma con un motivo scritto: il controllore smette" >> "$LOG"
		break
	fi
	haiku "è successo qualcosa"
	suite vivo > /dev/null
	if [ "$?" -eq 2 ]; then
		echo "$(date '+%F %T') la suite è ferma con un motivo scritto: il controllore smette" >> "$LOG"
		break
	fi
done
