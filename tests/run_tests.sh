#!/usr/bin/env bash
# =====================================================================
# run_tests.sh - automated regression tests for the daily batch
# Builds the programs, runs the batch on known inputs and checks
# return codes, outputs and control totals. Exit 0 = all tests pass.
# =====================================================================
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
T="$ROOT/tests"
OUT="$T/work"
PASS=0; FAIL=0
rm -rf "$OUT"; mkdir -p "$OUT"
make -s -C "$ROOT" all >/dev/null 2>&1 || { echo "BUILD FAILED"; exit 1; }

ok()   { PASS=$((PASS+1)); echo "  PASS  $1"; }
ko()   { FAIL=$((FAIL+1)); echo "  FAIL  $1"; }
check(){ if eval "$2"; then ok "$1"; else ko "$1"; fi; }

run()  { # run <case> <txn file> <account file> [BATCH_DATE]
  BATCH_DATE="${4:-20261208}" "$ROOT/run_batch.sh" "$2" "$3" "$OUT/$1" \
    > "$OUT/$1.log" 2>&1
  echo $?
}

echo "TC01 sample day: golden-file comparison"
rc=$(run tc01 "$ROOT/data/transactions.dat" "$ROOT/data/accounts.dat")
check "job ends with MAXCC=4 (rejects present)"   '[ "$rc" = 4 ]'
for f in daily_report.txt accounts_new.dat journal.dat \
         txn_rejects.dat post_rejects.dat; do
  check "$f matches expected" "diff -q '$T/expected/$f' '$OUT/tc01/$f' >/dev/null"
done

echo "TC02 every reject code is raised exactly once"
for c in V001 V002 V003 V004 V005 V006 V007 V008 P001 P002 P003 P004; do
  n=$(cat "$OUT/tc01/txn_rejects.dat" "$OUT/tc01/post_rejects.dat" \
      | cut -c59-62 | grep -c "^$c$")
  check "$c raised once" '[ "$n" = 1 ]'
done

echo "TC03 sort order matters: deposit dated 06/12 posts before withdrawal"
check "account 1000000006 closes at 180.00 USD" \
  "grep -q '^1000000006.*USD+0000000018000A' '$OUT/tc01/accounts_new.dat'"

echo "TC04 clean input: no rejects"
rc=$(run tc04 "$T/data/clean_transactions.dat" "$ROOT/data/accounts.dat")
check "job ends with MAXCC=0"                    '[ "$rc" = 0 ]'
check "report says NO REJECTS" "grep -q 'NO REJECTS' '$OUT/tc04/daily_report.txt'"

echo "TC05 empty input file"
rc=$(run tc05 "$T/data/empty_transactions.dat" "$ROOT/data/accounts.dat")
check "job ends with MAXCC=0"                    '[ "$rc" = 0 ]'
check "master copied unchanged (ignoring trailing blanks)" \
  "diff -q <(sed 's/ *\$//' '$ROOT/data/accounts.dat') \
           <(sed 's/ *\$//' '$OUT/tc05/accounts_new.dat') >/dev/null"
check "reconciliation OK" "grep -q 'RECONCILIATION: OK' '$OUT/tc05/daily_report.txt'"

echo "TC06 account master out of sequence"
rc=$(run tc06 "$ROOT/data/transactions.dat" "$T/data/accounts_out_of_sequence.dat")
check "job abends with RC=16"                    '[ "$rc" = 16 ]'
check "STEP030 reports the sequence error" \
  "grep -q 'OUT OF SEQUENCE' '$OUT/tc06.log'"
check "STEP040 bypassed (no report)" "[ ! -f '$OUT/tc06/daily_report.txt' ]"

echo "TC07 invalid BATCH_DATE parameter"
rc=$(run tc07 "$ROOT/data/transactions.dat" "$ROOT/data/accounts.dat" 20261340)
check "job abends with RC=16 in STEP010" \
  '[ "$rc" = 16 ] && grep -q "STEP010.*RC=0016" "$OUT/tc07.log"'

echo
echo "RESULT: $PASS passed, $FAIL failed"
[ "$FAIL" = 0 ]
