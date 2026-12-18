      *> ------------------------------------------------------------
      *> CPTREC - Account master record (80 bytes)
      *> File is sorted ascending on :PFX:-NUM-COMPTE.
      *> Usage: COPY CPTREC REPLACING ==:PFX:== BY ==CPT==.
      *> ------------------------------------------------------------
       01 :PFX:-RECORD.
      *>   Account number (matching key)
           05 :PFX:-NUM-COMPTE      PIC X(11).
           05 :PFX:-NOM-CLIENT      PIC X(30).
      *>   Account status
           05 :PFX:-STATUT          PIC X(01).
               88 :PFX:-ACTIF       VALUE "A".
               88 :PFX:-CLOTURE     VALUE "C".
      *>   Balance, sign stored as a leading character (+/-)
           05 :PFX:-SOLDE           PIC S9(11)V99
                                    SIGN LEADING SEPARATE.
      *>   Authorized overdraft (positive amount)
           05 :PFX:-DECOUVERT-AUT   PIC 9(07)V99.
      *>   Annual overdraft interest rate in percent (16.00 = 16 %)
           05 :PFX:-TAUX-AGIOS      PIC 9(02)V99.
      *>   Last update date YYYYMMDD
           05 :PFX:-DATE-MAJ        PIC 9(08).
      *>   Customer language for statements and letters (ISO 639-1).
      *>   Spaces = not provided yet, the bank default applies.
           05 :PFX:-CODE-LANGUE        PIC X(02).
                   88 :PFX:-LANGUE-FR      VALUE "FR".
                   88 :PFX:-LANGUE-EN      VALUE "EN".
                   88 :PFX:-LANGUE-CONNUE  VALUES "FR" "EN".
           05 FILLER                   PIC X(01).
           