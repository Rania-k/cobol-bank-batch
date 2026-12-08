       IDENTIFICATION DIVISION.
       PROGRAM-ID. DAILYRPT.
      *================================================================*
      * STEP040 - DAILYRPT : DAILY POSTING REPORT AND CONTROL TOTALS   *
      *                                                                *
      * INPUT   : TXNIN   - RAW DAILY TRANSACTIONS (FOR RECORD COUNT)  *
      *           JRNOUT  - JOURNAL OF POSTED TXNS, IN ACCOUNT ORDER   *
      *           TXNREJ  - REJECTS FROM STEP010                       *
      *           POSTREJ - REJECTS FROM STEP030                       *
      * OUTPUT  : RPTOUT  - 80-COLUMN PRINT REPORT                     *
      *                                                                *
      * THE REPORT ENDS WITH A RECONCILIATION:                         *
      *   RECORDS IN  =  POSTED + VALIDATION REJECTS + POSTING REJECTS *
      *                                                                *
      * RETURN CODES : 0 = RECONCILED, 8 = OUT OF BALANCE,             *
      *               16 = FILE ERROR                                  *
      *================================================================*
       ENVIRONMENT DIVISION.
       INPUT-OUTPUT SECTION.
       FILE-CONTROL.
           SELECT TXN-IN   ASSIGN TO TXNIN
                           ORGANIZATION IS LINE SEQUENTIAL
                           FILE STATUS  IS WS-FS.
           SELECT JRN-IN   ASSIGN TO JRNOUT
                           ORGANIZATION IS LINE SEQUENTIAL
                           FILE STATUS  IS WS-FS.
           SELECT VREJ-IN  ASSIGN TO TXNREJ
                           ORGANIZATION IS LINE SEQUENTIAL
                           FILE STATUS  IS WS-FS.
           SELECT PREJ-IN  ASSIGN TO POSTREJ
                           ORGANIZATION IS LINE SEQUENTIAL
                           FILE STATUS  IS WS-FS.
           SELECT RPT-OUT  ASSIGN TO RPTOUT
                           ORGANIZATION IS LINE SEQUENTIAL
                           FILE STATUS  IS WS-FS.

       DATA DIVISION.
       FILE SECTION.
       FD  TXN-IN.
       01  TXN-IN-RECORD           PIC X(50).
       FD  JRN-IN.
           COPY JRNREC.
       FD  VREJ-IN.
           COPY REJREC.
       FD  PREJ-IN.
           COPY REJREC REPLACING LEADING ==REJ-== BY ==PRJ-==.
       FD  RPT-OUT.
       01  RPT-LINE                PIC X(80).

       WORKING-STORAGE SECTION.
       01  WS-FS                   PIC X(02).
       01  WS-SWITCHES.
           05  WS-EOF-SW           PIC X(01).
               88  WS-EOF                    VALUE 'Y'.
               88  WS-NOT-EOF                VALUE 'N'.
       01  WS-PARMS.
           05  WS-BATCH-DATE       PIC X(08).
       01  WS-COUNTERS.
           05  WS-IN-CNT           PIC 9(07) VALUE ZERO.
           05  WS-POSTED-CNT       PIC 9(07) VALUE ZERO.
           05  WS-VREJ-CNT         PIC 9(07) VALUE ZERO.
           05  WS-PREJ-CNT         PIC 9(07) VALUE ZERO.
           05  WS-CHECK-CNT        PIC 9(07) VALUE ZERO.
       01  WS-BREAK.
           05  WS-PREV-ACCT        PIC X(10) VALUE SPACES.
           05  WS-PREV-CURR        PIC X(03).
           05  WS-ACCT-DEP         PIC 9(11)V99 VALUE ZERO.
           05  WS-ACCT-WDL         PIC 9(11)V99 VALUE ZERO.
      *    GRAND TOTALS ARE KEPT PER CURRENCY - NEVER ADD EUR TO USD.
       01  WS-CURR-TABLE.
           05  WS-CURR-ENTRY       OCCURS 3 TIMES
                                   INDEXED BY CX.
               10  WS-CT-CODE      PIC X(03).
               10  WS-CT-DEP       PIC 9(13)V99.
               10  WS-CT-WDL       PIC 9(13)V99.
               10  WS-CT-CNT       PIC 9(07).
       01  WS-ABEND-MSG            PIC X(60).

      *---------------------------- REPORT LINES ----------------------*
       01  HDR-1.
           05  FILLER              PIC X(30)
                   VALUE 'DAILY TRANSACTION POSTING RUN'.
           05  FILLER              PIC X(30) VALUE SPACES.
           05  FILLER              PIC X(12) VALUE 'BATCH DATE: '.
           05  HDR-DATE            PIC X(08).
       01  HDR-2.
           05  FILLER              PIC X(46)
                   VALUE 'ACCOUNT     TXN ID    DATE        TYPE'.
           05  FILLER              PIC X(34)
                   VALUE '      AMOUNT CUR     NEW BALANCE'.
       01  DASH-LINE               PIC X(80) VALUE ALL '-'.
       01  DTL-LINE.
           05  DTL-ACCT            PIC X(10).
           05  FILLER              PIC X(02) VALUE SPACES.
           05  DTL-TXN-ID          PIC X(08).
           05  FILLER              PIC X(02) VALUE SPACES.
           05  DTL-DATE            PIC X(10).
           05  FILLER              PIC X(02) VALUE SPACES.
           05  DTL-TYPE            PIC X(10).
           05  FILLER              PIC X(01) VALUE SPACES.
           05  DTL-AMOUNT          PIC ZZZ,ZZZ,ZZ9.99.
           05  FILLER              PIC X(01) VALUE SPACES.
           05  DTL-CURR            PIC X(03).
           05  FILLER              PIC X(01) VALUE SPACES.
           05  DTL-BAL             PIC ZZZ,ZZZ,ZZ9.99-.
       01  BRK-LINE.
           05  FILLER              PIC X(14) VALUE SPACES.
           05  FILLER              PIC X(10) VALUE 'DEPOSITS'.
           05  BRK-DEP             PIC ZZZ,ZZZ,ZZ9.99.
           05  FILLER              PIC X(04) VALUE SPACES.
           05  FILLER              PIC X(13) VALUE 'WITHDRAWALS'.
           05  BRK-WDL             PIC ZZZ,ZZZ,ZZ9.99.
           05  FILLER              PIC X(01) VALUE SPACES.
           05  BRK-CURR            PIC X(03).
       01  CUR-LINE.
           05  FILLER              PIC X(02) VALUE SPACES.
           05  CUR-CODE            PIC X(03).
           05  FILLER              PIC X(02) VALUE SPACES.
           05  CUR-CNT             PIC ZZZ,ZZ9.
           05  FILLER              PIC X(10) VALUE ' POSTED   '.
           05  FILLER              PIC X(05) VALUE 'DEP: '.
           05  CUR-DEP             PIC ZZ,ZZZ,ZZZ,ZZ9.99.
           05  FILLER              PIC X(08) VALUE '   WDL: '.
           05  CUR-WDL             PIC ZZ,ZZZ,ZZZ,ZZ9.99.
       01  REJ-LINE.
           05  FILLER              PIC X(02) VALUE SPACES.
           05  RJL-STEP            PIC X(08).
           05  FILLER              PIC X(02) VALUE SPACES.
           05  RJL-CODE            PIC X(04).
           05  FILLER              PIC X(02) VALUE SPACES.
           05  RJL-TXN-ID          PIC X(08).
           05  FILLER              PIC X(02) VALUE SPACES.
           05  RJL-ACCT            PIC X(10).
           05  FILLER              PIC X(02) VALUE SPACES.
           05  RJL-MSG             PIC X(38).
       01  CNT-LINE.
           05  FILLER              PIC X(02) VALUE SPACES.
           05  CNT-LABEL           PIC X(36).
           05  CNT-VALUE           PIC Z,ZZZ,ZZ9.
       01  MSG-LINE                PIC X(80).

       PROCEDURE DIVISION.
       0000-MAIN.
           PERFORM 1000-INITIALISE
           PERFORM 4000-COUNT-INPUT
           PERFORM 2000-POSTED-SECTION
           PERFORM 3000-REJECT-SECTION
           PERFORM 5000-SUMMARY
           CLOSE RPT-OUT
           STOP RUN.

       1000-INITIALISE.
           ACCEPT WS-BATCH-DATE FROM ENVIRONMENT 'BATCH_DATE'
           MOVE 'EUR' TO WS-CT-CODE(1)
           MOVE 'USD' TO WS-CT-CODE(2)
           MOVE 'VND' TO WS-CT-CODE(3)
           PERFORM VARYING CX FROM 1 BY 1 UNTIL CX > 3
               MOVE ZERO TO WS-CT-DEP(CX) WS-CT-WDL(CX) WS-CT-CNT(CX)
           END-PERFORM
           OPEN OUTPUT RPT-OUT
           PERFORM 8900-CHECK-FS
           MOVE WS-BATCH-DATE TO HDR-DATE
           WRITE RPT-LINE FROM HDR-1
           WRITE RPT-LINE FROM DASH-LINE.

      *----------------------------------------------------------------*
      * SECTION 1: POSTED TRANSACTIONS WITH A CONTROL BREAK ON ACCOUNT *
      *----------------------------------------------------------------*
       2000-POSTED-SECTION.
           MOVE 'POSTED TRANSACTIONS' TO MSG-LINE
           WRITE RPT-LINE FROM MSG-LINE
           WRITE RPT-LINE FROM HDR-2
           WRITE RPT-LINE FROM DASH-LINE
           OPEN INPUT JRN-IN
           PERFORM 8900-CHECK-FS
           SET WS-NOT-EOF TO TRUE
           PERFORM 8100-READ-JRN
           PERFORM UNTIL WS-EOF
               IF JRN-ACCT NOT = WS-PREV-ACCT
                  AND WS-PREV-ACCT NOT = SPACES
                   PERFORM 2200-ACCOUNT-BREAK
               END-IF
               PERFORM 2100-DETAIL
               PERFORM 8100-READ-JRN
           END-PERFORM
           IF WS-PREV-ACCT NOT = SPACES
               PERFORM 2200-ACCOUNT-BREAK
           END-IF
           CLOSE JRN-IN
           IF WS-POSTED-CNT = ZERO
               MOVE '  (NO TRANSACTIONS POSTED)' TO MSG-LINE
               WRITE RPT-LINE FROM MSG-LINE
           END-IF.

       2100-DETAIL.
           ADD 1 TO WS-POSTED-CNT
           MOVE JRN-ACCT    TO DTL-ACCT WS-PREV-ACCT
           MOVE JRN-CURR    TO WS-PREV-CURR
           MOVE JRN-TXN-ID  TO DTL-TXN-ID
           STRING JRN-DATE(1:4) '-' JRN-DATE(5:2) '-' JRN-DATE(7:2)
               DELIMITED BY SIZE INTO DTL-DATE
           MOVE JRN-AMOUNT  TO DTL-AMOUNT
           MOVE JRN-CURR    TO DTL-CURR
           MOVE JRN-NEW-BAL TO DTL-BAL
           SET CX TO 1
           SEARCH WS-CURR-ENTRY
               AT END
                   MOVE 'UNKNOWN CURRENCY IN JOURNAL' TO WS-ABEND-MSG
                   PERFORM 9900-ABORT
               WHEN WS-CT-CODE(CX) = JRN-CURR
                   ADD 1 TO WS-CT-CNT(CX)
           END-SEARCH
           IF JRN-TYPE = 'D'
               MOVE 'DEPOSIT'    TO DTL-TYPE
               ADD JRN-AMOUNT    TO WS-ACCT-DEP WS-CT-DEP(CX)
           ELSE
               MOVE 'WITHDRAWAL' TO DTL-TYPE
               ADD JRN-AMOUNT    TO WS-ACCT-WDL WS-CT-WDL(CX)
           END-IF
           WRITE RPT-LINE FROM DTL-LINE.

       2200-ACCOUNT-BREAK.
           MOVE WS-ACCT-DEP  TO BRK-DEP
           MOVE WS-ACCT-WDL  TO BRK-WDL
           MOVE WS-PREV-CURR TO BRK-CURR
           WRITE RPT-LINE FROM BRK-LINE
           MOVE SPACES TO RPT-LINE
           WRITE RPT-LINE
           MOVE ZERO TO WS-ACCT-DEP WS-ACCT-WDL.

      *----------------------------------------------------------------*
      * SECTION 2: REJECTED TRANSACTIONS FROM BOTH STEPS               *
      *----------------------------------------------------------------*
       3000-REJECT-SECTION.
           WRITE RPT-LINE FROM DASH-LINE
           MOVE 'REJECTED TRANSACTIONS' TO MSG-LINE
           WRITE RPT-LINE FROM MSG-LINE
           MOVE '  STEP      CODE  TXN ID    ACCOUNT     REASON'
             TO MSG-LINE
           WRITE RPT-LINE FROM MSG-LINE
           WRITE RPT-LINE FROM DASH-LINE
           OPEN INPUT VREJ-IN
           PERFORM 8900-CHECK-FS
           SET WS-NOT-EOF TO TRUE
           PERFORM UNTIL WS-EOF
               READ VREJ-IN
                   AT END SET WS-EOF TO TRUE
                   NOT AT END
                       ADD 1 TO WS-VREJ-CNT
                       MOVE REJ-STEP       TO RJL-STEP
                       MOVE REJ-CODE       TO RJL-CODE
                       MOVE REJ-TXN(1:8)   TO RJL-TXN-ID
                       MOVE REJ-TXN(9:10)  TO RJL-ACCT
                       MOVE REJ-MSG        TO RJL-MSG
                       WRITE RPT-LINE FROM REJ-LINE
               END-READ
           END-PERFORM
           CLOSE VREJ-IN
           OPEN INPUT PREJ-IN
           PERFORM 8900-CHECK-FS
           SET WS-NOT-EOF TO TRUE
           PERFORM UNTIL WS-EOF
               READ PREJ-IN
                   AT END SET WS-EOF TO TRUE
                   NOT AT END
                       ADD 1 TO WS-PREJ-CNT
                       MOVE PRJ-STEP       TO RJL-STEP
                       MOVE PRJ-CODE       TO RJL-CODE
                       MOVE PRJ-TXN(1:8)   TO RJL-TXN-ID
                       MOVE PRJ-TXN(9:10)  TO RJL-ACCT
                       MOVE PRJ-MSG        TO RJL-MSG
                       WRITE RPT-LINE FROM REJ-LINE
               END-READ
           END-PERFORM
           CLOSE PREJ-IN
           IF WS-VREJ-CNT + WS-PREJ-CNT = ZERO
               MOVE '  (NO REJECTS)' TO MSG-LINE
               WRITE RPT-LINE FROM MSG-LINE
           END-IF.

       4000-COUNT-INPUT.
           OPEN INPUT TXN-IN
           PERFORM 8900-CHECK-FS
           SET WS-NOT-EOF TO TRUE
           PERFORM UNTIL WS-EOF
               READ TXN-IN
                   AT END SET WS-EOF TO TRUE
                   NOT AT END ADD 1 TO WS-IN-CNT
               END-READ
           END-PERFORM
           CLOSE TXN-IN.

      *----------------------------------------------------------------*
      * SECTION 3: CONTROL TOTALS AND RECONCILIATION                   *
      *----------------------------------------------------------------*
       5000-SUMMARY.
           WRITE RPT-LINE FROM DASH-LINE
           MOVE 'TOTALS BY CURRENCY' TO MSG-LINE
           WRITE RPT-LINE FROM MSG-LINE
           PERFORM VARYING CX FROM 1 BY 1 UNTIL CX > 3
               IF WS-CT-CNT(CX) > ZERO
                   MOVE WS-CT-CODE(CX) TO CUR-CODE
                   MOVE WS-CT-CNT(CX)  TO CUR-CNT
                   MOVE WS-CT-DEP(CX)  TO CUR-DEP
                   MOVE WS-CT-WDL(CX)  TO CUR-WDL
                   WRITE RPT-LINE FROM CUR-LINE
               END-IF
           END-PERFORM
           WRITE RPT-LINE FROM DASH-LINE
           MOVE 'CONTROL TOTALS' TO MSG-LINE
           WRITE RPT-LINE FROM MSG-LINE
           MOVE 'RECORDS IN (TXNIN)'          TO CNT-LABEL
           MOVE WS-IN-CNT                     TO CNT-VALUE
           WRITE RPT-LINE FROM CNT-LINE
           MOVE 'POSTED'                      TO CNT-LABEL
           MOVE WS-POSTED-CNT                 TO CNT-VALUE
           WRITE RPT-LINE FROM CNT-LINE
           MOVE 'REJECTED BY VALIDATION (V)'  TO CNT-LABEL
           MOVE WS-VREJ-CNT                   TO CNT-VALUE
           WRITE RPT-LINE FROM CNT-LINE
           MOVE 'REJECTED BY POSTING (P)'     TO CNT-LABEL
           MOVE WS-PREJ-CNT                   TO CNT-VALUE
           WRITE RPT-LINE FROM CNT-LINE
           COMPUTE WS-CHECK-CNT =
               WS-POSTED-CNT + WS-VREJ-CNT + WS-PREJ-CNT
           IF WS-CHECK-CNT = WS-IN-CNT
               MOVE 'RECONCILIATION: OK  (IN = POSTED + REJECTED)'
                 TO MSG-LINE
               MOVE 0 TO RETURN-CODE
           ELSE
               MOVE '*** RECONCILIATION FAILED - OUT OF BALANCE ***'
                 TO MSG-LINE
               DISPLAY 'DAILYRPT  *** OUT OF BALANCE *** IN='
                       WS-IN-CNT ' ACCOUNTED=' WS-CHECK-CNT
               MOVE 8 TO RETURN-CODE
           END-IF
           WRITE RPT-LINE FROM MSG-LINE
           DISPLAY 'DAILYRPT  ' FUNCTION TRIM(MSG-LINE TRAILING).

       8100-READ-JRN.
           READ JRN-IN
               AT END SET WS-EOF TO TRUE
           END-READ.

       8900-CHECK-FS.
           IF WS-FS NOT = '00'
               STRING 'FILE OPEN ERROR, STATUS ' WS-FS
                   DELIMITED BY SIZE INTO WS-ABEND-MSG
               PERFORM 9900-ABORT
           END-IF.

       9900-ABORT.
           DISPLAY 'DAILYRPT  *** ABORT *** '
                   FUNCTION TRIM(WS-ABEND-MSG TRAILING)
           MOVE 16 TO RETURN-CODE
           STOP RUN.
