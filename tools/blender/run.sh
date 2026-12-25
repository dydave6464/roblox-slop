#!/bin/sh
# usage: tools/blender/run.sh build|render|verify args...
here=$(cd "$(dirname "$0")" && pwd)
s=$1; shift
if [ "$s" = build ]; then
	# Blender writes paths under the home folder (its configuration directory) into a .blend:
	# give it an empty one with a neutral name, so that no user name ends up in the models.
	home=$(mktemp -d /tmp/models-home.XXXXXX) || exit 1
	trap 'rm -rf "$home"' EXIT
	export HOME="$home"
fi
/Applications/Blender.app/Contents/MacOS/Blender -b --python "$here/$s.py" -- "$@" 2>&1 | grep -E 'Error|Traceback|File "|BUILT|Saved:|OK |FAIL'
