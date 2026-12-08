      *================================================================*
      * REJREC  - REJECTED TRANSACTION RECORD              LRECL = 100 *
      * REJ-CODE: Vnnn = VALIDATION STEP, Pnnn = POSTING STEP          *
      *================================================================*
       01  REJ-RECORD.
           05  REJ-TXN             PIC X(50).
           05  REJ-STEP            PIC X(08).
           05  REJ-CODE            PIC X(04).
           05  REJ-MSG             PIC X(38).
