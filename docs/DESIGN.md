# Design and implementation document: Daily Transaction Posting Batch

| Item | Value |
|---|---|
| Job name | `DAILYBAT` |
| Language | COBOL (fixed format), compiled with GnuCOBOL 3.x |
| Programs | `TXNVALID`, `TXNSORT`, `ACCTPOST`, `DAILYRPT` |
| Copybooks | `TXNREC`, `ACCTREC`, `REJREC`, `JRNREC` |
| Status | Learning / portfolio project, not production code |

## 1. Purpose

A bank receives one file of deposits and withdrawals per business day. The
job must:

1. reject records that are malformed (field-level validation),
2. apply the valid ones to the account master file, refusing those that break
   business rules (closed account, wrong currency, insufficient funds),
3. produce a new account master, a posting journal and a printed report,
4. prove with control totals that **no record was lost**:
   `records in = posted + rejected`.

This is the classic shape of mainframe batch processing: sequential
fixed-length files, a sort, a master-file update and a control report.

## 2. Job flow

```
 transactions.dat ──► STEP010 TXNVALID ──► txn_valid.dat ──► STEP020 TXNSORT
                           │                                       │
                           ▼                                       ▼
                    txn_rejects.dat                         txn_sorted.dat
                           │                                       │
 accounts.dat (old master) ─────────────────────────────► STEP030 ACCTPOST
                           │                          │        │        │
                           │                          ▼        ▼        ▼
                           │               accounts_new.dat  journal  post_rejects
                           │                                   │        │
                           └──────────────► STEP040 DAILYRPT ◄─┴────────┘
                                                   │
                                                   ▼
                                           daily_report.txt
```

`run_batch.sh` plays the role of the JCL: it maps each logical file name
(DD name such as `TXNIN`) to a physical file through `DD_<name>` environment
variables, runs the steps in order and stops the job when a step ends with
RC >= 8. `jcl/DAILYBAT.jcl` shows what the same job would look like on z/OS
(illustrative only, not executed).

## 3. Record layouts

All files are fixed-length records (LINE SEQUENTIAL under GnuCOBOL).

### TXNREC – daily transaction (LRECL 50)

| Pos | Len | Field | Picture | Notes |
|---|---|---|---|---|
| 1 | 8 | TXN-ID | X(8) | must not be blank |
| 9 | 10 | TXN-ACCT | X(10) | must be numeric |
| 19 | 1 | TXN-TYPE | X | `D` deposit, `W` withdrawal |
| 20 | 11 | TXN-AMOUNT | 9(9)V99 | implied decimal, > 0 |
| 31 | 8 | TXN-DATE | 9(8) | YYYYMMDD, valid, not after batch date |
| 39 | 3 | TXN-CURR | X(3) | `EUR`, `USD` or `VND` |
| 42 | 9 | filler | | |

### ACCTREC – account master (LRECL 60, sorted ascending on ACCT-NO)

| Pos | Len | Field | Picture |
|---|---|---|---|
| 1 | 10 | ACCT-NO | X(10) |
| 11 | 25 | ACCT-NAME | X(25) |
| 36 | 3 | ACCT-CURR | X(3) |
| 39 | 14 | ACCT-BAL | S9(11)V99 SIGN LEADING SEPARATE |
| 53 | 1 | ACCT-STATUS | `A` active, `C` closed |
| 54 | 7 | filler | |

### REJREC – rejected transaction (LRECL 100)

Original 50-byte transaction, then the step name (8), reject code (4) and
message (38).

### JRNREC – posting journal (LRECL 60)

Account, transaction id, date, type, amount, balance after posting, currency.

## 4. Program specifications

### STEP010 TXNVALID – validation

Reads every transaction and applies the checks below **in order**; the first
failure decides the reject code. Numeric class tests run before any
comparison or arithmetic on a field, so bad data can never cause a data
exception.

| Code | Rule |
|---|---|
| V001 | Transaction id is blank |
| V002 | Account number is not numeric |
| V003 | Type is not `D` or `W` |
| V004 | Amount is not numeric |
| V005 | Amount is zero |
| V006 | Date is not numeric or not a real calendar date (`FUNCTION TEST-DATE-YYYYMMDD`) |
| V007 | Date is after the batch date |
| V008 | Currency not in `EUR`, `USD`, `VND` |

The batch date comes from the `BATCH_DATE` parameter; a missing or invalid
date stops the job with RC 16 before any file is read.

### STEP020 TXNSORT – sort

COBOL `SORT ... USING ... GIVING` on account, date, transaction id. On a
mainframe this would normally be a DFSORT utility step (see the JCL). The
order matters: a deposit dated the 6th must be posted before a withdrawal
dated the 8th, otherwise the withdrawal would be wrongly refused.

### STEP030 ACCTPOST – master-file update ("balance line")

Both inputs are sorted by account. The program keeps one current key per
file and always advances the lower one; at end of file the key becomes
`HIGH-VALUES`, so the loop ends when both keys are `HIGH-VALUES`.

| Comparison | Action |
|---|---|
| txn key < master key | no master for this account: reject **P001** |
| txn key = master key | apply transaction to the master in memory |
| txn key > master key | write the (updated) master record, read next master |

Business rules when applying a transaction:

| Code | Rule |
|---|---|
| P002 | Account is closed |
| P003 | Transaction currency differs from account currency |
| P004 | Withdrawal is larger than the current balance |

Each posted transaction writes a journal line with the new balance. The
program also checks that the old master is in ascending sequence; if not, it
stops with RC 16 instead of producing a wrong new master.

### STEP040 DAILYRPT – report and reconciliation

Prints three sections on 80 columns:

1. posted transactions, with a control break (sub-totals) per account,
2. all rejects from both steps with code and reason,
3. totals per currency (amounts in different currencies are never added
   together) and control totals.

It ends with the reconciliation `records in = posted + V rejects + P rejects`.
If this does not hold the report prints `RECONCILIATION FAILED` and the step
ends with RC 8.

## 5. Return codes

| RC | Meaning | Job behaviour |
|---|---|---|
| 0 | Normal end | continue |
| 4 | Warning: some records rejected | continue |
| 8 | Report out of balance | stop job |
| 16 | Parameter, file or sequence error | stop job, later steps bypassed |

## 6. Test plan

`tests/run_tests.sh` (or `make test`) builds the programs and runs:

| Case | Input | Expected |
|---|---|---|
| TC01 | sample day (20 txns, 6 accounts) | MAXCC 4; report, new master, journal and both reject files identical to `tests/expected/` |
| TC02 | same | each code V001–V008 and P001–P004 raised exactly once |
| TC03 | same | account 1000000006 ends at 180.00 USD (sort order respected) |
| TC04 | 2 valid txns | MAXCC 0, report says "NO REJECTS" |
| TC05 | empty file | MAXCC 0, master copied unchanged, reconciliation OK |
| TC06 | master out of sequence | STEP030 RC 16, STEP040 bypassed |
| TC07 | invalid BATCH_DATE | STEP010 RC 16 |

The expected files were produced by a run and then checked by hand against
the sample data (for example account 1000000001: 2,500.00 + 500.00 −
1,200.00 = 1,800.00 EUR). GitHub Actions runs the same tests on every push.

## 7. Troubleshooting notes

Real problems met while building the project:

* **File status 35 in DAILYRPT.** The step opened the raw transaction file
  last (after reading the journal and both reject files) and got status 35
  (file not found) although the file existed; `strace` showed the runtime
  never even tried to open it. Opening the transaction file **first** fixed
  it. The root cause inside GnuCOBOL 3.1.2 was not confirmed; the fix is
  covered by TC01.
* **Works on one compiler version, fails on another.** All tests passed
  locally with GnuCOBOL 3.1.2 but failed in GitHub Actions with 3.2: the
  report showed 0 posted transactions and the reconciliation failed (RC 8).
  `cat -A` on the journal showed NUL bytes at the end of each record:
  `INITIALIZE JRN-RECORD` does not touch `FILLER`, so the filler kept
  low-values. GnuCOBOL 3.2 validates LINE SEQUENTIAL data on read and
  refused those records. Fix: `MOVE SPACES TO JRN-RECORD` before filling the
  fields. Lesson: initialise the whole record area, and run the tests on
  the target compiler version (the CI now does this on every push).
* **Trailing blanks.** LINE SEQUENTIAL output drops trailing spaces, so a
  master file copied unchanged is not byte-identical to its input. TC05
  strips trailing blanks before comparing.
* **Diagnosing a failed step.** Every program displays its record counts
  and, on abort, a reason and file status. Running a program with
  `COB_SET_TRACE=Y` after compiling with `-ftraceall` prints every paragraph
  executed.

## 8. Limitations and next steps

* No duplicate-transaction check (would need a table or an indexed file).
* LINE SEQUENTIAL files stand in for fixed-block datasets; no VSAM, DB2 or
  CICS.
* Single report page with no page headers or page breaks.
* Possible extensions: an indexed (VSAM-like) master for random access, a
  restart/checkpoint design, and overdraft limits per account.
