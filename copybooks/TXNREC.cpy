      *================================================================*
      * TXNREC  - DAILY TRANSACTION RECORD                 LRECL = 50  *
      *================================================================*
       01  TXN-RECORD.
           05  TXN-ID              PIC X(08).
           05  TXN-ACCT            PIC X(10).
           05  TXN-TYPE            PIC X(01).
               88  TXN-DEPOSIT               VALUE 'D'.
               88  TXN-WITHDRAWAL            VALUE 'W'.
               88  TXN-TYPE-VALID            VALUE 'D' 'W'.
           05  TXN-AMOUNT          PIC 9(09)V99.
           05  TXN-DATE            PIC 9(08).
           05  TXN-CURR            PIC X(03).
               88  TXN-CURR-VALID            VALUE 'EUR' 'USD' 'VND'.
           05  FILLER              PIC X(09).
