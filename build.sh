#!/bin/sh
# Build and run the nightly account update batch (GnuCOBOL, run in WSL)
# Usage: ./build.sh          compile then run
#        ./build.sh build    compile only

# Stop at the first failing command
set -e

# Always work from the project root, wherever the script is called from
cd "$(dirname "$0")"

# Output folders are not tracked by git, create them if missing
mkdir -p bin data/out

echo "== Compiling MAJCPT"
cobc -x -free -I copy -o bin/majcpt src/MAJCPT.cbl

if [ "$1" = "build" ]; then
    exit 0
fi

echo "== Running MAJCPT"
# Keep the return code instead of stopping on a non zero value
set +e
./bin/majcpt
rc=$?
echo "== MAJCPT ended with return code $rc"
exit $rc