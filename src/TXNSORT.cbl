       IDENTIFICATION DIVISION.
       PROGRAM-ID. TXNSORT.
      *================================================================*
      * STEP020 - TXNSORT : SORT VALID TXNS FOR THE POSTING STEP       *
      *                                                                *
      * INPUT   : TXNOK   - VALID TRANSACTIONS (ANY ORDER)             *
      * OUTPUT  : TXNSRT  - SORTED BY ACCOUNT, DATE, TRANSACTION ID    *
      *                                                                *
      * ON A MAINFRAME THIS STEP WOULD USUALLY BE A DFSORT/SYNCSORT    *
      * UTILITY STEP; HERE IT USES THE COBOL SORT VERB.                *
      * RETURN CODES : 0 = OK, 16 = SORT FAILED                        *
      *================================================================*
       ENVIRONMENT DIVISION.
       INPUT-OUTPUT SECTION.
       FILE-CONTROL.
           SELECT TXN-IN   ASSIGN TO TXNOK
                           ORGANIZATION IS LINE SEQUENTIAL.
           SELECT TXN-OUT  ASSIGN TO TXNSRT
                           ORGANIZATION IS LINE SEQUENTIAL.
           SELECT SORT-WK  ASSIGN TO SORTWK.

       DATA DIVISION.
       FILE SECTION.
       FD  TXN-IN.
       01  TXN-IN-RECORD           PIC X(50).
       FD  TXN-OUT.
       01  TXN-OUT-RECORD          PIC X(50).
       SD  SORT-WK.
           COPY TXNREC REPLACING LEADING ==TXN-== BY ==SRT-==.

       PROCEDURE DIVISION.
       0000-MAIN.
           SORT SORT-WK
               ON ASCENDING KEY SRT-ACCT
                                SRT-DATE
                                SRT-ID
               USING  TXN-IN
               GIVING TXN-OUT
           IF SORT-RETURN NOT = ZERO
               DISPLAY 'TXNSORT   *** ABORT *** SORT-RETURN = '
                       SORT-RETURN
               MOVE 16 TO RETURN-CODE
           ELSE
               DISPLAY 'TXNSORT   SORT COMPLETED'
               MOVE 0 TO RETURN-CODE
           END-IF
           STOP RUN.
