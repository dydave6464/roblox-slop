#!/bin/bash
# One part of a run (started by tests/run.luau): part.sh <seconds> <specs>. Standard input is a pipe that the run holds
# open and never writes to. When it closes the run has ended, however that came about, and when the seconds are over the
# part hangs: in both cases the Lune process started here is stopped, by its process id.
limit=$1
shift
exec 3<&0
lune run tests/run.luau --part "$@" </dev/null 3<&- &
part=$!
(
	read -r -t "$limit" _ <&3
	kill -9 "$part"
) >/dev/null 2>&1 &
guard=$!
exec 3<&-
wait "$part" 2>/dev/null
code=$?
kill "$guard" 2>/dev/null
exit "$code"
