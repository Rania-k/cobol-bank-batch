      *================================================================*
      * JRNREC  - POSTING JOURNAL (ONE LINE PER POSTED TXN) LRECL = 60 *
      *================================================================*
       01  JRN-RECORD.
           05  JRN-ACCT            PIC X(10).
           05  JRN-TXN-ID          PIC X(08).
           05  JRN-DATE            PIC 9(08).
           05  JRN-TYPE            PIC X(01).
           05  JRN-AMOUNT          PIC 9(09)V99.
           05  JRN-NEW-BAL         PIC S9(11)V99
                                   SIGN IS LEADING SEPARATE.
           05  JRN-CURR            PIC X(03).
           05  FILLER              PIC X(05).
