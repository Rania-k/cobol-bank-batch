       IDENTIFICATION DIVISION.
       PROGRAM-ID. ACCTPOST.
      *================================================================*
      * STEP030 - ACCTPOST : POST SORTED TXNS TO THE ACCOUNT MASTER    *
      *                                                                *
      * CLASSIC SEQUENTIAL "BALANCE LINE" MASTER-FILE UPDATE:          *
      * OLD MASTER + SORTED TXNS  ->  NEW MASTER + JOURNAL + REJECTS   *
      *                                                                *
      * INPUT   : ACCTIN  - OLD ACCOUNT MASTER, SORTED BY ACCT-NO      *
      *           TXNSRT  - VALID TXNS SORTED BY ACCT, DATE, ID        *
      * OUTPUT  : ACCTOUT - NEW ACCOUNT MASTER                         *
      *           JRNOUT  - JOURNAL OF POSTED TXNS (JRNREC)            *
      *           POSTREJ - TXNS REJECTED BY BUSINESS RULES (REJREC)   *
      *                                                                *
      * BUSINESS RULES                                                 *
      *   P001 ACCOUNT NOT FOUND ON MASTER                             *
      *   P002 ACCOUNT IS CLOSED                                       *
      *   P003 TXN CURRENCY DIFFERS FROM ACCOUNT CURRENCY              *
      *   P004 WITHDRAWAL WOULD MAKE THE BALANCE NEGATIVE              *
      *                                                                *
      * RETURN CODES : 0 = ALL POSTED, 4 = SOME REJECTED,              *
      *               16 = MASTER OUT OF SEQUENCE OR FILE ERROR        *
      *================================================================*
       ENVIRONMENT DIVISION.
       INPUT-OUTPUT SECTION.
       FILE-CONTROL.
           SELECT ACCT-IN  ASSIGN TO ACCTIN
                           ORGANIZATION IS LINE SEQUENTIAL
                           FILE STATUS  IS WS-FS-ACCT-IN.
           SELECT TXN-IN   ASSIGN TO TXNSRT
                           ORGANIZATION IS LINE SEQUENTIAL
                           FILE STATUS  IS WS-FS-TXN-IN.
           SELECT ACCT-OUT ASSIGN TO ACCTOUT
                           ORGANIZATION IS LINE SEQUENTIAL
                           FILE STATUS  IS WS-FS-ACCT-OUT.
           SELECT JRN-OUT  ASSIGN TO JRNOUT
                           ORGANIZATION IS LINE SEQUENTIAL
                           FILE STATUS  IS WS-FS-JRN.
           SELECT REJ-OUT  ASSIGN TO POSTREJ
                           ORGANIZATION IS LINE SEQUENTIAL
                           FILE STATUS  IS WS-FS-REJ.

       DATA DIVISION.
       FILE SECTION.
       FD  ACCT-IN.
           COPY ACCTREC.
       FD  TXN-IN.
           COPY TXNREC.
       FD  ACCT-OUT.
       01  ACCT-OUT-RECORD         PIC X(60).
       FD  JRN-OUT.
           COPY JRNREC.
       FD  REJ-OUT.
           COPY REJREC.

       WORKING-STORAGE SECTION.
       01  WS-FILE-STATUS.
           05  WS-FS-ACCT-IN       PIC X(02).
           05  WS-FS-TXN-IN        PIC X(02).
           05  WS-FS-ACCT-OUT      PIC X(02).
           05  WS-FS-JRN           PIC X(02).
           05  WS-FS-REJ           PIC X(02).
       01  WS-KEYS.
           05  WS-MAST-KEY         PIC X(10).
           05  WS-TXN-KEY          PIC X(10).
           05  WS-PREV-MAST-KEY    PIC X(10) VALUE LOW-VALUES.
       01  WS-COUNTERS.
           05  WS-MAST-READ        PIC 9(07) VALUE ZERO.
           05  WS-TXN-READ         PIC 9(07) VALUE ZERO.
           05  WS-POSTED           PIC 9(07) VALUE ZERO.
           05  WS-REJECTED         PIC 9(07) VALUE ZERO.
       01  WS-WORK.
           05  WS-NEW-BAL          PIC S9(11)V99.
           05  WS-REJ-CODE         PIC X(04).
           05  WS-REJ-MSG          PIC X(38).
       01  WS-ABEND-MSG            PIC X(60).

       PROCEDURE DIVISION.
       0000-MAIN.
           PERFORM 1000-INITIALISE
           PERFORM 2000-MATCH
               UNTIL WS-MAST-KEY = HIGH-VALUES
                 AND WS-TXN-KEY  = HIGH-VALUES
           PERFORM 9000-TERMINATE
           STOP RUN.

       1000-INITIALISE.
           OPEN INPUT  ACCT-IN TXN-IN
           IF WS-FS-ACCT-IN NOT = '00' OR WS-FS-TXN-IN NOT = '00'
               MOVE 'CANNOT OPEN INPUT FILES' TO WS-ABEND-MSG
               PERFORM 9900-ABORT
           END-IF
           OPEN OUTPUT ACCT-OUT JRN-OUT REJ-OUT
           IF WS-FS-ACCT-OUT NOT = '00' OR WS-FS-JRN NOT = '00'
              OR WS-FS-REJ NOT = '00'
               MOVE 'CANNOT OPEN OUTPUT FILES' TO WS-ABEND-MSG
               PERFORM 9900-ABORT
           END-IF
           PERFORM 8000-READ-MASTER
           PERFORM 8100-READ-TXN.

      *----------------------------------------------------------------*
      * BALANCE LINE: COMPARE THE CURRENT KEYS AND ADVANCE THE LOWER.  *
      * HIGH-VALUES IN A KEY MEANS THAT FILE HAS REACHED END OF FILE.  *
      *----------------------------------------------------------------*
       2000-MATCH.
           EVALUATE TRUE
               WHEN WS-TXN-KEY < WS-MAST-KEY
                   MOVE 'P001' TO WS-REJ-CODE
                   MOVE 'ACCOUNT NOT FOUND ON MASTER' TO WS-REJ-MSG
                   PERFORM 2900-REJECT
                   PERFORM 8100-READ-TXN
               WHEN WS-TXN-KEY = WS-MAST-KEY
                   PERFORM 2100-APPLY-TXN
                   PERFORM 8100-READ-TXN
               WHEN OTHER
                   WRITE ACCT-OUT-RECORD FROM ACCT-RECORD
                   PERFORM 8000-READ-MASTER
           END-EVALUATE.

       2100-APPLY-TXN.
           EVALUATE TRUE
               WHEN ACCT-CLOSED
                   MOVE 'P002' TO WS-REJ-CODE
                   MOVE 'ACCOUNT IS CLOSED' TO WS-REJ-MSG
                   PERFORM 2900-REJECT
               WHEN TXN-CURR NOT = ACCT-CURR
                   MOVE 'P003' TO WS-REJ-CODE
                   MOVE 'CURRENCY DIFFERS FROM ACCOUNT'
                     TO WS-REJ-MSG
                   PERFORM 2900-REJECT
               WHEN TXN-WITHDRAWAL AND TXN-AMOUNT > ACCT-BAL
                   MOVE 'P004' TO WS-REJ-CODE
                   MOVE 'INSUFFICIENT FUNDS' TO WS-REJ-MSG
                   PERFORM 2900-REJECT
               WHEN OTHER
                   PERFORM 2200-POST
           END-EVALUATE.

       2200-POST.
           IF TXN-DEPOSIT
               COMPUTE WS-NEW-BAL = ACCT-BAL + TXN-AMOUNT
                   ON SIZE ERROR
                       MOVE 'BALANCE OVERFLOW' TO WS-ABEND-MSG
                       PERFORM 9900-ABORT
               END-COMPUTE
           ELSE
               COMPUTE WS-NEW-BAL = ACCT-BAL - TXN-AMOUNT
           END-IF
           MOVE WS-NEW-BAL TO ACCT-BAL
           MOVE SPACES TO JRN-RECORD
           MOVE TXN-ACCT   TO JRN-ACCT
           MOVE TXN-ID     TO JRN-TXN-ID
           MOVE TXN-DATE   TO JRN-DATE
           MOVE TXN-TYPE   TO JRN-TYPE
           MOVE TXN-AMOUNT TO JRN-AMOUNT
           MOVE ACCT-BAL   TO JRN-NEW-BAL
           MOVE TXN-CURR   TO JRN-CURR
           WRITE JRN-RECORD
           ADD 1 TO WS-POSTED.

       2900-REJECT.
           MOVE TXN-RECORD  TO REJ-TXN
           MOVE 'ACCTPOST'  TO REJ-STEP
           MOVE WS-REJ-CODE TO REJ-CODE
           MOVE WS-REJ-MSG  TO REJ-MSG
           WRITE REJ-RECORD
           ADD 1 TO WS-REJECTED.

       8000-READ-MASTER.
           READ ACCT-IN
               AT END
                   MOVE HIGH-VALUES TO WS-MAST-KEY
               NOT AT END
                   ADD 1 TO WS-MAST-READ
                   MOVE ACCT-NO TO WS-MAST-KEY
                   IF WS-MAST-KEY NOT > WS-PREV-MAST-KEY
                       STRING 'ACCOUNT MASTER OUT OF SEQUENCE AT '
                              ACCT-NO DELIMITED BY SIZE
                         INTO WS-ABEND-MSG
                       PERFORM 9900-ABORT
                   END-IF
                   MOVE WS-MAST-KEY TO WS-PREV-MAST-KEY
           END-READ.

       8100-READ-TXN.
           READ TXN-IN
               AT END
                   MOVE HIGH-VALUES TO WS-TXN-KEY
               NOT AT END
                   ADD 1 TO WS-TXN-READ
                   MOVE TXN-ACCT TO WS-TXN-KEY
           END-READ.

       9000-TERMINATE.
           CLOSE ACCT-IN TXN-IN ACCT-OUT JRN-OUT REJ-OUT
           DISPLAY 'ACCTPOST  MASTER RECORDS   : ' WS-MAST-READ
           DISPLAY 'ACCTPOST  TXNS READ        : ' WS-TXN-READ
           DISPLAY 'ACCTPOST  TXNS POSTED      : ' WS-POSTED
           DISPLAY 'ACCTPOST  TXNS REJECTED    : ' WS-REJECTED
           IF WS-REJECTED > ZERO
               MOVE 4 TO RETURN-CODE
           ELSE
               MOVE 0 TO RETURN-CODE
           END-IF.

       9900-ABORT.
           DISPLAY 'ACCTPOST  *** ABORT *** '
                   FUNCTION TRIM(WS-ABEND-MSG TRAILING)
           MOVE 16 TO RETURN-CODE
           STOP RUN.
