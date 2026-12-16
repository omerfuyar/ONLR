#!/bin/sh
# Runs the samples' tests with shuild's --test, as many at once as the computer has processors: every sample's, or those of the samples
# named after it, such as coinrun.
# The samples are ONLR's tests (DESIGN.md, section 16), and shuild.c says how each runs. LOVE names LÖVE's executable, love if it is not set.
# The editor's tests need OpenECS laid out as a release in OpenECS/, which git ignores. Without it, they are skipped.
# build/tests/tests.log holds each test's pass or FAIL with the seconds that it took.
# It prints the lines that a sample reports, such as the frame time of samples/speed, and the log's end of each test that fails.
set -u
cd "$(dirname "$0")/../.." || exit 2

# On Windows, in Git Bash, shuild is an .exe, and only the samples' tests of the engine run (DESIGN 16); CC names the compiler, gcc if it is not set.
case "$(uname -s)" in
MINGW* | MSYS* | CYGWIN*) extension=.exe ;;
*) extension= ;;
esac
compiler=${CC:-gcc}

mkdir -p build/tests
if ! "$compiler" shuild.c -o "shuild.ignore$extension" -Wno-format-truncation 2> build/tests/shuild.log; then
    cat build/tests/shuild.log
    exit 2
fi

"./shuild.ignore$extension" -c "$compiler" --test "$@" > build/tests/tests.log 2>&1
status=$?
grep -v -E "^pass |all [0-9]+ tests passed" build/tests/tests.log
exit $status
