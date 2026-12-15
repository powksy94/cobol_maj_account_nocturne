      *> ---------------------------------------------------------------------
      *>     TRXREC - Daily transaction record (80 bytes)
      *>     File is sorted ascending on account number, date, time.
      *> ---------------------------------------------------------------------
       01 TRX-RECORD.
      *>   Matching key : account number
           05 TRX-NUM-COMPTE           PIC X(11).
           05 TRX-DATE                 PIC 9(08).
           05 TRX-HEURE                PIC 9(06).
      *>   Operation code, drive debit or credit
           05 TRX-CODE                 PIC X(02).
      *>       CB = card payment, VE = outgoing transfer,
      *>       PR = direct debit, FR = bank fees
               88 TRX-DEBIT            VALUES "CB" "VE" "PR" "FR".
      *>       VR = incoming transfer
               88 TRX-CREDIT           VALUE "VR".

      *>   Unsigned amount, the direction comes from TRX-CODE
           05 TRX-MONTANT              PIC 9(09)V99.
           05 TRX-LIBELLE              PIC X(30).
           05 TRX-REFERENCE            PIC X(12).
           