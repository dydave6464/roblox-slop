#!/bin/sh
# usage: tools/blender/guns/export.sh <folder of the numbers> <assets/models> [gun...]
# Blender writes paths under the home folder into its files: give it an empty one with a neutral name.
here=$(cd "$(dirname "$0")" && pwd)
data=$1; models=$2; shift 2
[ $# -gt 0 ] || set -- rifle gatling scatter lance launcher carbine
home=$(mktemp -d /tmp/models-home.XXXXXX) || exit 1
trap 'rm -rf "$home"' EXIT
export HOME="$home"
for gun; do
	/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python "$here/build.py" -- "$gun" "$data" "export=$models" 2>&1 | grep -E "Error|Traceback|EXPORTED|GUN"
done
