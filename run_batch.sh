#!/usr/bin/env bash
# =====================================================================
# run_batch.sh - JCL-style driver for the daily posting batch
#
# Each STEP maps logical file names (DD names) to physical files with
# DD_<name> environment variables, the GnuCOBOL equivalent of JCL DD
# statements. After every step the return code is checked, like
# COND= / IF RC logic in JCL: RC 0-4 continues, RC >= 8 stops the job.
#
# Usage: ./run_batch.sh [TXN_FILE] [ACCOUNT_MASTER] [WORK_DIR]
#        BATCH_DATE=YYYYMMDD ./run_batch.sh      (default 20261208)
# =====================================================================
set -u
ROOT="$(cd "$(dirname "$0")" && pwd)"
TXN_FILE="${1:-$ROOT/data/transactions.dat}"
ACCT_FILE="${2:-$ROOT/data/accounts.dat}"
WORK="${3:-$ROOT/work}"
export BATCH_DATE="${BATCH_DATE:-20261208}"
BIN="$ROOT/bin"
MAXRC=0

mkdir -p "$WORK"
echo "JOB DAILYBAT  BATCH_DATE=$BATCH_DATE  WORK=$WORK"

step() {            # step <STEPNAME> <PROGRAM>
  local name=$1 pgm=$2
  "$BIN/$pgm"
  local rc=$?
  printf '%-8s %-8s RC=%04d\n' "$name" "$pgm" "$rc"
  (( rc > MAXRC )) && MAXRC=$rc
  if (( rc >= 8 )); then
    echo "JOB DAILYBAT  *** ABENDED IN $name - FOLLOWING STEPS BYPASSED ***"
    exit "$rc"
  fi
}

# //STEP010 EXEC PGM=TXNVALID
export DD_TXNIN="$TXN_FILE"
export DD_TXNOK="$WORK/txn_valid.dat"
export DD_TXNREJ="$WORK/txn_rejects.dat"
step STEP010 TXNVALID

# //STEP020 EXEC PGM=TXNSORT
export DD_TXNSRT="$WORK/txn_sorted.dat"
export DD_SORTWK="$WORK/sortwk.tmp"
step STEP020 TXNSORT

# //STEP030 EXEC PGM=ACCTPOST
export DD_ACCTIN="$ACCT_FILE"
export DD_ACCTOUT="$WORK/accounts_new.dat"
export DD_JRNOUT="$WORK/journal.dat"
export DD_POSTREJ="$WORK/post_rejects.dat"
step STEP030 ACCTPOST

# //STEP040 EXEC PGM=DAILYRPT
export DD_RPTOUT="$WORK/daily_report.txt"
step STEP040 DAILYRPT

echo "JOB DAILYBAT  ENDED  MAXCC=$(printf '%04d' $MAXRC)"
echo "Report: $WORK/daily_report.txt"
exit "$MAXRC"
