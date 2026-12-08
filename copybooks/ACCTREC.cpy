      *================================================================*
      * ACCTREC - ACCOUNT MASTER RECORD (SORTED BY ACCT-NO) LRECL = 60 *
      *================================================================*
       01  ACCT-RECORD.
           05  ACCT-NO             PIC X(10).
           05  ACCT-NAME           PIC X(25).
           05  ACCT-CURR           PIC X(03).
           05  ACCT-BAL            PIC S9(11)V99
                                   SIGN IS LEADING SEPARATE.
           05  ACCT-STATUS         PIC X(01).
               88  ACCT-ACTIVE               VALUE 'A'.
               88  ACCT-CLOSED               VALUE 'C'.
           05  FILLER              PIC X(07).
