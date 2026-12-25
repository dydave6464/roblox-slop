#!/bin/sh
# usage: tools/blender/wings/export.sh <folder of the numbers> <assets/models> <wing...>
# Blender writes paths under the home folder into its files: give it an empty one with a neutral name.
here=$(cd "$(dirname "$0")" && pwd)
data=$1; models=$2; shift 2
home=$(mktemp -d /tmp/models-home.XXXXXX) || exit 1
trap 'rm -rf "$home"' EXIT
export HOME="$home"
for wing; do
	/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python "$here/build.py" -- "$wing" "$data" "export=$models" 2>&1 | grep -E "Error|Traceback|EXPORTED|WING|FAULT"
done
