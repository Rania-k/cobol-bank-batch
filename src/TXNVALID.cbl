       IDENTIFICATION DIVISION.
       PROGRAM-ID. TXNVALID.
      *================================================================*
      * STEP010 - TXNVALID : FIELD-LEVEL VALIDATION OF DAILY TXNS      *
      *                                                                *
      * INPUT   : TXNIN   - RAW DAILY TRANSACTIONS (TXNREC)            *
      * OUTPUT  : TXNOK   - TRANSACTIONS THAT PASSED ALL CHECKS        *
      *           TXNREJ  - REJECTED TRANSACTIONS WITH REASON (REJREC) *
      * PARM    : ENV BATCH_DATE (YYYYMMDD) - BUSINESS DATE OF THE RUN *
      *                                                                *
      * RETURN CODES : 0 = ALL RECORDS VALID                           *
      *                4 = ONE OR MORE RECORDS REJECTED                *
      *               16 = BAD PARAMETER OR FILE ERROR (ABORT)         *
      *================================================================*
       ENVIRONMENT DIVISION.
       INPUT-OUTPUT SECTION.
       FILE-CONTROL.
           SELECT TXN-IN   ASSIGN TO TXNIN
                           ORGANIZATION IS LINE SEQUENTIAL
                           FILE STATUS  IS WS-FS-IN.
           SELECT TXN-OK   ASSIGN TO TXNOK
                           ORGANIZATION IS LINE SEQUENTIAL
                           FILE STATUS  IS WS-FS-OK.
           SELECT TXN-REJ  ASSIGN TO TXNREJ
                           ORGANIZATION IS LINE SEQUENTIAL
                           FILE STATUS  IS WS-FS-REJ.

       DATA DIVISION.
       FILE SECTION.
       FD  TXN-IN.
           COPY TXNREC.
       FD  TXN-OK.
       01  TXN-OK-RECORD           PIC X(50).
       FD  TXN-REJ.
           COPY REJREC.

       WORKING-STORAGE SECTION.
       01  WS-FILE-STATUS.
           05  WS-FS-IN            PIC X(02).
           05  WS-FS-OK            PIC X(02).
           05  WS-FS-REJ           PIC X(02).
       01  WS-SWITCHES.
           05  WS-EOF-SW           PIC X(01) VALUE 'N'.
               88  WS-EOF                    VALUE 'Y'.
       01  WS-PARMS.
           05  WS-BATCH-DATE-X     PIC X(08).
           05  WS-BATCH-DATE       REDEFINES WS-BATCH-DATE-X
                                   PIC 9(08).
       01  WS-COUNTERS.
           05  WS-READ-CNT         PIC 9(07) VALUE ZERO.
           05  WS-OK-CNT           PIC 9(07) VALUE ZERO.
           05  WS-REJ-CNT          PIC 9(07) VALUE ZERO.
       01  WS-REJ-WORK.
           05  WS-REJ-CODE         PIC X(04).
           05  WS-REJ-MSG          PIC X(38).
       01  WS-ABEND-MSG            PIC X(60).

       PROCEDURE DIVISION.
       0000-MAIN.
           PERFORM 1000-INITIALISE
           PERFORM 2000-PROCESS UNTIL WS-EOF
           PERFORM 9000-TERMINATE
           STOP RUN.

       1000-INITIALISE.
           ACCEPT WS-BATCH-DATE-X FROM ENVIRONMENT 'BATCH_DATE'
           IF WS-BATCH-DATE-X IS NOT NUMERIC
              OR FUNCTION TEST-DATE-YYYYMMDD(WS-BATCH-DATE) NOT = 0
               MOVE 'BATCH_DATE MISSING OR INVALID (YYYYMMDD)'
                 TO WS-ABEND-MSG
               PERFORM 9900-ABORT
           END-IF
           OPEN INPUT  TXN-IN
           IF WS-FS-IN NOT = '00'
               MOVE 'CANNOT OPEN TXNIN' TO WS-ABEND-MSG
               PERFORM 9900-ABORT
           END-IF
           OPEN OUTPUT TXN-OK TXN-REJ
           IF WS-FS-OK NOT = '00' OR WS-FS-REJ NOT = '00'
               MOVE 'CANNOT OPEN OUTPUT FILES' TO WS-ABEND-MSG
               PERFORM 9900-ABORT
           END-IF
           PERFORM 8000-READ-TXN.

       2000-PROCESS.
           PERFORM 2100-VALIDATE
           IF WS-REJ-CODE = SPACES
               WRITE TXN-OK-RECORD FROM TXN-RECORD
               ADD 1 TO WS-OK-CNT
           ELSE
               MOVE TXN-RECORD  TO REJ-TXN
               MOVE 'TXNVALID'  TO REJ-STEP
               MOVE WS-REJ-CODE TO REJ-CODE
               MOVE WS-REJ-MSG  TO REJ-MSG
               WRITE REJ-RECORD
               ADD 1 TO WS-REJ-CNT
           END-IF
           PERFORM 8000-READ-TXN.

      *----------------------------------------------------------------*
      * CHECKS ARE APPLIED IN ORDER - THE FIRST FAILURE IS REPORTED.   *
      * NUMERIC CLASS TESTS COME BEFORE ANY ARITHMETIC ON A FIELD.     *
      *----------------------------------------------------------------*
       2100-VALIDATE.
           MOVE SPACES TO WS-REJ-WORK
           EVALUATE TRUE
               WHEN TXN-ID = SPACES
                   MOVE 'V001' TO WS-REJ-CODE
                   MOVE 'MISSING TRANSACTION ID' TO WS-REJ-MSG
               WHEN TXN-ACCT IS NOT NUMERIC
                   MOVE 'V002' TO WS-REJ-CODE
                   MOVE 'ACCOUNT NUMBER NOT NUMERIC' TO WS-REJ-MSG
               WHEN NOT TXN-TYPE-VALID
                   MOVE 'V003' TO WS-REJ-CODE
                   MOVE 'INVALID TRANSACTION TYPE' TO WS-REJ-MSG
               WHEN TXN-AMOUNT IS NOT NUMERIC
                   MOVE 'V004' TO WS-REJ-CODE
                   MOVE 'AMOUNT NOT NUMERIC' TO WS-REJ-MSG
               WHEN TXN-AMOUNT = ZERO
                   MOVE 'V005' TO WS-REJ-CODE
                   MOVE 'AMOUNT MUST BE GREATER THAN ZERO'
                     TO WS-REJ-MSG
               WHEN TXN-DATE IS NOT NUMERIC
                   MOVE 'V006' TO WS-REJ-CODE
                   MOVE 'INVALID TRANSACTION DATE' TO WS-REJ-MSG
               WHEN FUNCTION TEST-DATE-YYYYMMDD(TXN-DATE) NOT = 0
                   MOVE 'V006' TO WS-REJ-CODE
                   MOVE 'INVALID TRANSACTION DATE' TO WS-REJ-MSG
               WHEN TXN-DATE > WS-BATCH-DATE
                   MOVE 'V007' TO WS-REJ-CODE
                   MOVE 'FUTURE-DATED TRANSACTION' TO WS-REJ-MSG
               WHEN NOT TXN-CURR-VALID
                   MOVE 'V008' TO WS-REJ-CODE
                   MOVE 'UNSUPPORTED CURRENCY' TO WS-REJ-MSG
           END-EVALUATE.

       8000-READ-TXN.
           READ TXN-IN
               AT END
                   SET WS-EOF TO TRUE
               NOT AT END
                   ADD 1 TO WS-READ-CNT
           END-READ
           IF WS-FS-IN NOT = '00' AND WS-FS-IN NOT = '10'
               MOVE 'READ ERROR ON TXNIN' TO WS-ABEND-MSG
               PERFORM 9900-ABORT
           END-IF.

       9000-TERMINATE.
           CLOSE TXN-IN TXN-OK TXN-REJ
           DISPLAY 'TXNVALID  RECORDS READ     : ' WS-READ-CNT
           DISPLAY 'TXNVALID  RECORDS VALID    : ' WS-OK-CNT
           DISPLAY 'TXNVALID  RECORDS REJECTED : ' WS-REJ-CNT
           IF WS-REJ-CNT > ZERO
               MOVE 4 TO RETURN-CODE
           ELSE
               MOVE 0 TO RETURN-CODE
           END-IF.

       9900-ABORT.
           DISPLAY 'TXNVALID  *** ABORT *** '
                   FUNCTION TRIM(WS-ABEND-MSG TRAILING)
           DISPLAY 'TXNVALID  FILE STATUS IN/OK/REJ: '
                   WS-FS-IN '/' WS-FS-OK '/' WS-FS-REJ
           MOVE 16 TO RETURN-CODE
           STOP RUN.
