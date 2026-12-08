# COBOL Bank Batch: daily transaction posting

[![tests](https://github.com/Rania-k/cobol-bank-batch/actions/workflows/tests.yml/badge.svg)](https://github.com/Rania-k/cobol-bank-batch/actions/workflows/tests.yml)

A small, runnable COBOL batch job in the style of a mainframe banking
application: it validates a day's transactions, sorts them, posts them to an
account master file and prints a control report that reconciles every record.

It is a **learning project** I built to practise COBOL and batch design
(GnuCOBOL on Linux, no mainframe). It shows the things a COBOL team works
with every day: fixed-length record layouts in copybooks, file status
handling, a sort step, a sequential master-file update, control breaks,
return codes, a JCL-style job, a design document and automated tests.

*Résumé en français [plus bas](#résumé-en-français).*

## What it does

```
transactions ─► TXNVALID ─► TXNSORT ─► ACCTPOST ─► DAILYRPT ─► report
                  │                      │   │
               rejects (V)     new master   rejects (P)
```

| Step | Program | Job |
|---|---|---|
| STEP010 | `TXNVALID` | 8 field checks (id, account, type, amount, date, currency); bad records go to a reject file with a reason code |
| STEP020 | `TXNSORT` | `SORT` on account, date, id |
| STEP030 | `ACCTPOST` | balance-line update of the account master; rejects unknown or closed accounts, currency mismatches and overdrafts |
| STEP040 | `DAILYRPT` | 80-column report with per-account sub-totals, totals per currency, reject list and the reconciliation *records in = posted + rejected* |

Full specification, record layouts, return codes and test plan:
**[docs/DESIGN.md](docs/DESIGN.md)**.

## Run it

Needs GnuCOBOL 3.x (`sudo apt install gnucobol`, or `brew install gnucobol`).

```bash
make            # compile the 4 programs into bin/
make run        # run the job on data/ -> work/daily_report.txt
make test       # 28 automated checks
```

Different date or files:

```bash
BATCH_DATE=20261208 ./run_batch.sh my_txns.dat my_accounts.dat out_dir
```

### Job log

```
STEP010  TXNVALID RC=0004
STEP020  TXNSORT  RC=0000
STEP030  ACCTPOST RC=0004
DAILYRPT  RECONCILIATION: OK  (IN = POSTED + REJECTED)
STEP040  DAILYRPT RC=0000
JOB DAILYBAT  ENDED  MAXCC=0004
```

### Extract of the report

```
1000000001  T0000001  2026-12-07  DEPOSIT            500.00 EUR       3,000.00
1000000001  T0000002  2026-12-08  WITHDRAWAL       1,200.00 EUR       1,800.00
              DEPOSITS          500.00    WITHDRAWALS        1,200.00 EUR
...
  ACCTPOST  P004  T0000003  1000000002  INSUFFICIENT FUNDS
...
CONTROL TOTALS
  RECORDS IN (TXNIN)                         20
  POSTED                                      8
  REJECTED BY VALIDATION (V)                  8
  REJECTED BY POSTING (P)                     4
RECONCILIATION: OK  (IN = POSTED + REJECTED)
```

Full output: [tests/expected/daily_report.txt](tests/expected/daily_report.txt).

## Repository layout

```
src/         COBOL programs (fixed format, columns 8-72)
copybooks/   record layouts shared by the programs
data/        sample input: 20 transactions, 6 accounts
jcl/         illustrative z/OS JCL for the same job (not executed)
run_batch.sh JCL-style driver: DD names, step return codes, stop on RC>=8
tests/       regression tests, test data and expected outputs
docs/        design and implementation document
```

## Testing

`make test` runs 7 test cases (28 checks): a golden-file comparison of every
output, one record for each of the 12 reject codes, the effect of sort order
on posting, a clean file, an empty file, an out-of-sequence master (job must
stop with RC 16) and a bad date parameter. GitHub Actions runs them on every
push. Problems I met and how I diagnosed them are in the
[troubleshooting notes](docs/DESIGN.md#7-troubleshooting-notes).

---

## Résumé en français

**Traitement batch bancaire en COBOL** : un petit projet d'apprentissage,
exécutable avec GnuCOBOL, qui reproduit une chaîne batch de type mainframe.

* **TXNVALID** contrôle chaque transaction (8 règles : identifiant, compte,
  type, montant, date, devise) et écrit les rejets avec un code motif.
* **TXNSORT** trie les transactions valides par compte, date et identifiant.
* **ACCTPOST** met à jour le fichier maître des comptes (algorithme de
  rapprochement séquentiel « balance line ») et rejette les comptes inconnus
  ou clôturés, les devises incohérentes et les découverts.
* **DAILYRPT** édite un état de 80 colonnes avec ruptures par compte, totaux
  par devise, liste des rejets et un **contrôle de cohérence** :
  enregistrements lus = enregistrements traités + rejetés.

Le projet comprend des copybooks, la gestion des *file status* et des codes
retour, un script d'enchaînement inspiré du JCL (plus un exemple de JCL z/OS),
un **document de conception** ([docs/DESIGN.md](docs/DESIGN.md), en anglais)
et **28 tests automatisés** (`make test`).

## License

MIT
