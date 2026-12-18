#!/bin/sh
# Build and run the nightly account update batch (GnuCOBOL, run in WSL)
# Usage: ./build.sh          compile then run
#        ./build.sh build    compile only
#
# The program only knows logical file names (ASSIGN TO COMPTES ...).
# GnuCOBOL maps each one to the path held in DD_<name>, like a JCL DD card.
# Any of them can be overridden from the command line, for example:
#   DD_COMPTES=data/test/comptes-non-trie.dat ./build.sh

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

# File assignments: keep the caller's value, else use the default path
export DD_COMPTES="${DD_COMPTES:-data/comptes.dat}"
export DD_TRANSAC="${DD_TRANSAC:-data/transactions.dat}"
export DD_COMPTMAJ="${DD_COMPTMAJ:-data/out/comptes-maj.dat}"
export DD_REJETS="${DD_REJETS:-data/out/rejets.dat}"
export DD_RAPPORT="${DD_RAPPORT:-data/out/rapport.txt}"
export DD_RELEVES="${DD_RELEVES:-data/out/releves.dat}"

echo "== Running MAJCPT"
echo "   COMPTES  = $DD_COMPTES"
echo "   TRANSAC  = $DD_TRANSAC"
echo "   COMPTMAJ = $DD_COMPTMAJ"
echo "   REJETS   = $DD_REJETS"
echo "   RAPPORT  = $DD_RAPPORT"
echo "   RELEVES  = $DD_RELEVES"

# Keep the return code instead of stopping on a non zero value
set +e
./bin/majcpt
rc=$?
echo "== MAJCPT ended with return code $rc"
exit $rc