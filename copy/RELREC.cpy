      *>   -------------------------------------------------------------
      *>   RELREC - Statement data record (120 bytes)
      *>   One record per active account, read by the document
      *>   composition tool that prints the statement in the
      *>   customer's language. Data only, no text.
      *>   -------------------------------------------------------------
       01  REL-RECORD.
           05  REL-NUM-COMPTE          PIC X(11).
           05  REL-NOM-CLIENT          PIC X(30).
      *>   Language of the statement template (ISO 639-1)
           05  REL-CODE-LANGUE         PIC X(02).
               88  REL-LANGUE-FR           VALUE "FR".
               88  REL-LANGUE-EN           VALUE "EN".
      *>   Statement date YYYYMMDD
           05  REL-DATE-ARRETE          PIC 9(08).
      *>   Balance before the day's movements
           05  REL-SOLDE-INIT          PIC S9(11)V99
                                       SIGN LEADING SEPARATE.
      *>   Accepted movements of the day
           05  REL-TOT-CREDITS         PIC 9(11)V99.
           05  REL-TOT-DEBITS          PIC 9(11)V99.
           05  REL-AGIOS               PIC 9(09)V99.
      *>   Balance after movements and agios
           05  REL-SOLDE-FIN           PIC S9(11)V99
                                       SIGN LEADING SEPARATE.
           05  FILLER                  PIC X(04).
