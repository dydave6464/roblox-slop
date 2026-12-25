#!/bin/sh
# Run the Python tests of the tools and every tests/*.spec.luau with Lune; exit 0 only if all pass.
# The specs run in 2 to 4 parts at the same time, by how busy the computer is (TEST_PARTS=1 to 4 decides it by hand).
# With names only these specs run: tools/test.sh trade_ui shop_ui
# A part that hangs is stopped after five times its known duration and a minute (TEST_LIMIT=seconds decides it by hand).
cd "$(dirname "$0")/.." || exit 1
for name in "$@"; do
	case $name in
	-*)
		echo "tools/test.sh takes names of specs, no options: $name (TEST_PARTS=4 sets the number of parts)" >&2
		exit 1
		;;
	esac
done
if [ $# -gt 0 ]; then
	exec lune run tests/run.luau --parts "${TEST_PARTS:-1}" "$@"
fi
python3 -I tests/upload_models_test.py && python3 -I tests/studio_test.py && exec lune run tests/run.luau --parts "${TEST_PARTS:-auto}"
