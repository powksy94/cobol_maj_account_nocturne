      *>   -------------------------------------------------------------
      *>   REJREC - Rejected transaction record (120 bytes)
      *>   Full image of the transaction followed by the reason.
      *>   -------------------------------------------------------------
       01  REJ-RECORD.
           05  REJ-TRANSACTION      PIC X(80).
           05  REJ-CODE            PIC X(03).
               88  REJ-CPT-INEXISTANT  VALUE "R01".
               88  REJ-CPT-CLOTURE     VALUE "R02".
               88  REJ-DECOUVERT       VALUE "R03".
               88  REJ-CODE-OPE        VALUE "R04".
               88  REJ-MONTANT         VALUE "R05".
               88  REJ-SEQUENCE        VALUE "R06".
           05  REJ-MOTIF           PIC X(37).
           