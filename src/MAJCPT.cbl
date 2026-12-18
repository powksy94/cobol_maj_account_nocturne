      *>   =============================================================
      *>   MAJCPT - Nightly account update batch
      *>   Matches the account master file with the daily transaction
      *>   file (both sorted on account number), applies the business
      *>   rules, charges overdraft interest (agios), writes the updated
      *>   master file, the rejected transactions and a control report
      *>   with the accounting balance check. Also writes one statement
      *>   record per active account, in the customer's language, for
      *>   the document composition tool.
      *>   Return codes:   0 = OK, 4 = rejects present,
      *>                   12 = accounting imbalance, 16 = abnormal end
      *>   =============================================================
       identification division.
       program-id. MAJCPT.

       environment division.
       input-output section.
       file-control.
      *>   Logical file names only: the real paths are given at run time
      *>   throught the DD_<name> environment variables, like JCL DD cards
      *>   The same executable runs on test or production data.

      *>   Input: account master file, sorted by account number
           select F-COMPTES
               assign to COMPTES
               organization is line sequential
               file STATUS is WS-FS-CPT.
      *>   Input: daily transactions, sorted by account, date, time
           select F-TRANSACTIONS
               assign to TRANSAC
               organization is line sequential
               file STATUS is WS-FS-TRX.
      *>   Output: updated account master file
           select F-COMPTES-MAJ
               assign to COMPTMAJ
               organization is line sequential
               file STATUS is WS-FS-MAJ.
      *>   Output: rejected transactions
           select F-REJETS
               assign to REJETS
               organization is line sequential
               file STATUS is WS-FS-REJ.
      *>   Output: financial control report for the accounting team
           select F-RAPPORT
               assign to RAPPORT
               organization is line sequential
               file STATUS is WS-FS-RAP.
      *>   Output: statement data for the document composition tool
           select F-RELEVES
               assign to RELEVES
               organization is line sequential
               file status is WS-FS-REL.
       
       data division.
       file section.
       fd F-COMPTES.
       copy CPTREC replacing ==:PFX:== by ==CPT==.

       fd F-TRANSACTIONS.
       copy TRXREC.
       
       fd F-COMPTES-MAJ.
       copy CPTREC replacing ==:PFX:== by ==MAJ==.

       fd F-REJETS.
       copy REJREC.

      *>   One printed line of the report
       fd F-RAPPORT.
       01  RAP-LIGNE                   PIC X(80).
      *>   One statement data record per ative account
       fd F-RELEVES.
       copy RELREC.

       working-storage section.
      *> File STATUS of every file ("00" = OK, "10" = end of file)
       01  WS-FILE-STATUS.
           05  WS-FS-CPT           PIC X(02) VALUE SPACES.
           05  WS-FS-TRX           PIC X(02) VALUE SPACES.
           05  WS-FS-MAJ           PIC X(02) VALUE SPACES.
           05  WS-FS-REJ           PIC X(02) VALUE SPACES.
           05  WS-FS-RAP           PIC X(02) VALUE SPACES.
           05  WS-FS-REL           PIC X(02) VALUE SPACES.

      *>   Matching keys: set to HIGH-VALUES at end of file so that the
      *>   other file is always processed first
       01  WS-CLES.
           05  WS-CLES-CPT         PIC X(11) VALUE LOW-VALUES.
           05 WS-CLES-TRX          PIC X(11) VALUE LOW-VALUES.
      *>   Previous keys, used to check the sort order
           05  WS-CLES-CPT-PREC    PIC X(11) VALUE LOW-VALUES.
      *>   Account + date + time = first 25 bytes of a transaction
           05  WS-CLES-TRX-PREC    PIC X(25) VALUE LOW-VALUES.

      *>   Loop control for reading the next valid transaction
       01  WS-ETAT-LECTURE-TRX     PIC X(01) VALUE "N".
           88 WS-TRX-A-LIRE        VALUE "N".
           88 WS-TRX-LUE           VALUE "O".

      *>   Account being processed: all updates are done here, then the 
      *>   record is written once all its transactions are applied
       copy CPTREC replacing ==:PFX:== by ==WS-CPT==.

      *>   Reason of the current reject, set before 7000-ECRIRE-REJET
       01  WS-REJET.  
           05  WS-REJ-CODE             PIC X(03) VALUE SPACES.
           05  WS-REJ-MOTIF            PIC X(37) VALUE SPACES.

      *>   Run counters
       01  WS-COMPTEURS.
           05  WS-NB-CPT-LUS           PIC 9(07) VALUE 0.
           05  WS-NB-CPT-ECRITS        PIC 9(07) VALUE 0.
           05  WS-NB-CPT-AGIOS         PIC 9(07) VALUE 0.
           05  WS-NB-TRX-LUES          PIC 9(07) VALUE 0.
           05  WS-NB-TRX-TRAITEES      PIC 9(07) VALUE 0.
           05  WS-NB-TRX-ACCEPTEES     PIC 9(07) VALUE 0.
           05  WS-NB-REJETS            PIC 9(07) VALUE 0.
           05  WS-NB-RELEVES           PIC 9(07) VALUE 0.
           05  WS-NB-RELEVES-FR        PIC 9(07) VALUE 0.
           05  WS-NB-RELEVES-EN        PIC 9(07) VALUE 0.
           05  WS-NB-LANGUE-DEFAUT     PIC 9(07) VALUE 0.

      *>   Bank default language, used when thee customer has none
       01  WS-LANGUE-DEFAUT            PIC X(02) VALUE "FR".
      *>   Statement date YYYYMMDD: the run date
       01  WS-DATE-ARRETE              PIC 9(08) VALUE 0.

      *>   Movements of the current account, for its statement.
      *>   Reset each time a new account is read.
       01  WS-CUMULS-COMPTE.
           05  WS-CUM-SOLDE-INIT       PIC S9(11)V99   VALUE 0.
           05  WS-CUM-CREDITS          PIC 9(11)V99    VALUE 0.
           05  WS-CUM-DEBITS           PIC 9(11)V99    VALUE 0.
           05  WS-CUM-AGIOS            PIC 9(09)V99    VALUE 0.

      *>   Reject counters by reason: entry n counts code R0n
       01  WS-REJET-PAR-CODE.
           05  WS-NB-REJETS-CODE       PIC 9(07) VALUE 0
                                       OCCURS 6 TIMES.
      *>   Table subscript, taken from the reject code digits
       01  WS-IDX                      PIC 9(02) VALUE 0.

      *>   Reject reason labels for the report. FILLER entries hold
      *>   the values, the REDEFINES gives them back as a table.
       01  WS-LIB-MOTIFS-VALEURS.
           05  FILLER PIC X(40) VALUE "R01 COMPTE INEXISTANT .........".
           05  FILLER PIC X(40) VALUE "R02 COMPTE CLOTURE ............".
           05  FILLER PIC X(40) VALUE "R03 DEPASSEMENT DECOUVERT .....".
           05  FILLER PIC X(40) VALUE "R04 CODE OPERATION INVALIDE ...".
           05  FILLER PIC X(40) VALUE "R05 MONTANT NUL OU NON NUM ....".
           05  FILLER PIC X(40) VALUE "R06 RUPTURE DE SEQUENCE .......".
       01  WS-LIB-MOTIFS REDEFINES WS-LIB-MOTIFS-VALEURS.
           05  WS-LIB-MOTIF            PIC X(40) OCCURS 6 TIMES.


      *>   Amounts for the accounting check. Wider than one balance
      *>   because they add up every account.
       01  WS-TOTAUX.
           05  WS-TOT-SOLDES-INIT      PIC S9(13)V99 VALUE 0.
           05  WS-TOT-CREDITS          PIC S9(13)V99 VALUE 0.
           05  WS-TOT-DEBITS           PIC S9(13)V99 VALUE 0.
           05  WS-TOT-AGIOS            PIC S9(13)V99 VALUE 0.
           05  WS-TOT-SOLDES-ATTENDUS  PIC S9(13)V99 VALUE 0.
           05  WS-TOT-SOLDES-FIN       PIC S9(13)V99 VALUE 0.
           05  WS-ECART                PIC S9(13)V99 VALUE 0.

      *>   Work fields for the overdraft check and the agios
       01  WS-CALCULS.
      *>       Balance if the debit were applied
           05 WS-SOLDE-PROJETE          PIC S9(11)V99 VALUE 0.
      *>       Lowest balance allowed: minus the authorized overdraft
           05 WS-SOLDE-PLANCHER        PIC S9(11)V99 VALUE 0.
      *>       Daily overdraft interest of the current account
           05 WS-AGIOS                 PIC S9(09)V99 VALUE 0.

      *>   Edited fields for display (sign, decimal point)
       01  WS-AFFICHAGE.
           05 WS-MONTANT-AFF           PIC -(12)9.99.
           05 WS-SOLDE-AFF             PIC -(12)9.99.

      *>   Run date and time, from FUNCTION CURRENT-DATE
       01  WS-DATE-SYSTEME.
           05  WS-DS-AAAA              PIC X(04).
           05  WS-DS-MM                PIC X(02).
           05  WS-DS-JJ                PIC X(02).
           05  WS-DS-HH                PIC X(02).
           05  WS-DS-MN                PIC X(02).
           05  WS-DS-SS                PIC X(02).
           05  FILLER                  PIC X(07).

      *>   ---------------- Report line layouts (80 chars) -------------
       01  WS-LIGNE-TIRETS             PIC X(80) VALUE ALL "=".

       01  WS-LIGNE-TITRE.
           05 FILLER                   PIC X(40)
                       VALUE "MAJCPT - ARRETE COMPTABLE NOCTURNE".
           05  FILLER                  PIC X(09) VALUE "EDITE LE ".
           05  WS-LT-DATE              PIC X(10).
           05  FILLER                  PIC X(03) VALUE " A ".
           05  WS-LT-HEURE             PIC X(08).
           05  FILLER                  PIC X(10) VALUE SPACES.

       01  WS-LIGNE-SECTION.
           05  FILLER                  PIC X(01) VALUE SPACES.
           05  WS-LS-TITRE             PIC X(79).

      *>   Label + counter
       01  WS-LIGNE-COMPTEUR.
           05  FILLER                  PIC X(03) VALUE SPACES.
           05  WS-LC-LIBELLE           PIC X(40).
           05  WS-LC-VALEUR            PIC Z(06)9.
           05  FILLER                  PIC X(30) VALUE SPACES.

      *>   Label + amount
       01  WS-LIGNE-MONTANT.
           05  FILLER                  PIC X(03) VALUE SPACES.
           05  WS-LM-LIBELLE           PIC X(40).
           05  WS-LM-VALEUR            PIC -(14)9.99.
           05  FILLER                  PIC X(19) VALUE SPACES.


       procedure division.
      *>   ----------------------------------------------------------------
      *>   Main flow: init, matching loop until both files are 
      *>   exhausted, then accounting check and report
      *>   ----------------------------------------------------------------
      *>   cobol-lint CL002 0000-principal
       0000-PRINCIPAL.
           perform 1000-INITIALISATION
           perform 2000-RAPPROCHEMENT
               until WS-CLES-CPT = HIGH-VALUES
                 and WS-CLES-TRX = HIGH-VALUES
           perform 9000-FIN
           stop run.

      *>   -------------------------------------------------------------
      *>   Open files and prime the loop with the first record of each
      *>   -------------------------------------------------------------
       1000-INITIALISATION.
           open input F-COMPTES
           if WS-FS-CPT not = "00"
               display "MAJCPT - OPEN COMPTES FAILED, FS=" WS-FS-CPT
               perform 9900-ABANDON
           end-if
           open input F-TRANSACTIONS
           if WS-FS-TRX not = "00"
               display "MAJCPT - OPEN TRANSACTION FAILED, FS="
                       WS-FS-TRX
               perform 9900-ABANDON
           end-if
           open output F-COMPTES-MAJ
           if WS-FS-MAJ not = "00"
               display "MAJCPT - OPEN COMPTES-MAJ FAILED, FS="
                   WS-FS-MAJ
               perform 9900-ABANDON
           end-if
           open output F-REJETS
           if WS-FS-REJ not = "00"
               display "MAJCPT - OPEN REJETS FAILED, FS=" WS-FS-REJ
               perform 9900-ABANDON
           end-if
           open output F-RAPPORT
           if WS-FS-RAP not = "00"
               display "MAJCPT - OPEN RAPPORT FAILED, FS=" WS-FS-RAP
               perform 9900-ABANDON
           end-if
           open output F-RELEVES
           if WS-FS-REL not = "00"
               display "MAJCPT - OPEN RELEVES FAILED, FS=" WS-FS-REL
               perform 9900-ABANDON
           end-if
      *>   Statement date: first 8 chars of CURRENT-DATE (YYYYMMDD)
           move function current-date(1:8) to WS-DATE-ARRETE

           perform 8100-LIRE-COMPTE
           perform 8200-LIRE-TRANSACTION.

      *>   ----------------------------------------------------------------
      *>   Balance line algorithm: compare both keys, process the lowest
      *>   ----------------------------------------------------------------
       2000-RAPPROCHEMENT.
           evaluate true
      *>       No more transactions for this account: write it out
               when WS-CLES-CPT < WS-CLES-TRX
                   perform 2100-ECRIRE-COMPTE
                   perform 8100-LIRE-COMPTE
      *>       Transactions for the current account
               when WS-CLES-CPT = WS-CLES-TRX
                   perform 2200-TRAITER-TRANSACTION
                   perform 8200-LIRE-TRANSACTION
      *>       Transaction whose account does not exist
               when other
                   move "R01"                  to WS-REJ-CODE
                   move "COMPTE INEXISTANT"    to WS-REJ-MOTIF
                   perform 7000-ECRIRE-REJET
                   perform 8200-LIRE-TRANSACTION
           end-evaluate.

      *>   -------------------------------------------------------------
      *>   End of an account: charge the agios, write the account
      *>   in its final state to the new master file
      *>   -------------------------------------------------------------
       2100-ECRIRE-COMPTE.
           perform 2150-CALCULER-AGIOS
           perform 2160-ECRIRE-RELEVE
           add WS-CPT-SOLDE to WS-TOT-SOLDES-FIN
           move WS-CPT-RECORD to MAJ-RECORD
           write MAJ-RECORD
           if WS-FS-MAJ not = "00"
               display "MAJCPT - WRITE COMPTES-MAJ FAILED, FS="
                       WS-FS-MAJ
                   perform 9900-ABANDON
           end-if
           add 1 to WS-NB-CPT-ECRITS.

      *>   -------------------------------------------------------------
      *>   Daily agios on a negative end of day balance:
      *>   |balance| x annual rate / 100 / 365, rounded to the cent
      *>   -------------------------------------------------------------
       2150-CALCULER-AGIOS.
           if WS-CPT-SOLDE < 0 and WS-CPT-TAUX-AGIOS > 0
               compute WS-AGIOS rounded =
                   (0 - WS-CPT-SOLDE) * WS-CPT-TAUX-AGIOS / 100 / 365
                   on size error
                       display "MAJCPT - AGIOS OVERFLOW ON "
                               WS-CPT-NUM-COMPTE
                           perform 9900-ABANDON
               end-compute
      *>       A very small overdraft can round down to 0.00
               if WS-AGIOS > 0
                   subtract WS-AGIOS from WS-CPT-SOLDE
                       on size error
                           display "MAJCPT - BALANCE OVERFLOW ON "
                                   WS-CPT-NUM-COMPTE
                           perform 9900-ABANDON
                   end-subtract
                   add WS-AGIOS to WS-TOT-AGIOS
                   move WS-AGIOS to WS-CUM-AGIOS
                   add 1 to WS-NB-CPT-AGIOS
                   move WS-AGIOS       to WS-MONTANT-AFF
                   move WS-CPT-SOLDE   to WS-SOLDE-AFF
                   display "AGIOS  " WS-CPT-NUM-COMPTE "   "
                           WS-MONTANT-AFF " SOLDE " WS-SOLDE-AFF
               end-if
           end-if.        

      *>   -------------------------------------------------------------
      *>   Statement data for an active account, in the customer's
      *>   language. A missing or unknown code falls back to the bank
      *>   default and is counted in the repport. The master file is
      *>   left unchanged so that the data team can fix it.
      *>   -------------------------------------------------------------
       2160-ECRIRE-RELEVE.
           if WS-CPT-ACTIF
               move spaces             to REL-RECORD
               move WS-CPT-NUM-COMPTE  to REL-NUM-COMPTE
               move WS-CPT-NOM-CLIENT  to REL-NOM-CLIENT
               if WS-CPT-LANGUE-CONNUE
                   move WS-CPT-CODE-LANGUE to REL-CODE-LANGUE
               else
                   move WS-LANGUE-DEFAUT   to REL-CODE-LANGUE
                   add 1 to WS-NB-LANGUE-DEFAUT
                   display "LANGUE " WS-CPT-NUM-COMPTE " CODE '"
                           WS-CPT-CODE-LANGUE "' INCONNU, "
                           WS-LANGUE-DEFAUT " PAR DEFAUT"
               end-if
               move WS-DATE-ARRETE     to REL-DATE-ARRETE
               move WS-CUM-SOLDE-INIT  to REL-SOLDE-INIT
               move WS-CUM-CREDITS     to REL-TOT-CREDITS
               move WS-CUM-DEBITS      to REL-TOT-DEBITS
               move WS-CUM-AGIOS       to REL-AGIOS
               move WS-CPT-SOLDE       to REL-SOLDE-FIN
               write REL-RECORD
               if WS-FS-REL not = "00"
                   display "MAJCPT - WRITE RELEVES FAILED, FS="
                           WS-FS-REL
                   perform 9900-ABANDON
               end-if
               add 1 to WS-NB-RELEVES
               evaluate true
                   when REL-LANGUE-FR
                       add 1 to WS-NB-RELEVES-FR
                   when REL-LANGUE-EN
                       add 1 to WS-NB-RELEVES-EN
               end-evaluate
           end-if.
           
      *>   --------------------------------------------------------------
      *>   Apply one transaction to the current account
      *>   Checks are done in order, the first failing one rejects
      *>   --------------------------------------------------------------
       2200-TRAITER-TRANSACTION.
           add 1 to WS-NB-TRX-TRAITEES
           evaluate true
      *>       Only active accounts can receive movements
               when not WS-CPT-ACTIF
                   move "R02"                  to WS-REJ-CODE
                   move "COMPTE CLOTURE"       to WS-REJ-MOTIF
                   perform 7000-ECRIRE-REJET
      *>       Unknown operation code: direction cannot be decided
               when not TRX-DEBIT and not TRX-CREDIT
                   move "R04"                  to WS-REJ-CODE
                   move "CODE OPERATION INVALIDE"
                                               to WS-REJ-MOTIF
                   perform 7000-ECRIRE-REJET
      *>       Amount must be numeric (tested first) and not zero
               when TRX-MONTANT not numeric
                   move "R05"                  to WS-REJ-CODE
                   move "MONTANT NON NUMERIQUE"    to WS-REJ-MOTIF
                   perform 7000-ECRIRE-REJET
               when TRX-MONTANT = 0
                   move "R05"                  to WS-REJ-CODE
                   move "MONTANT NUL"          to WS-REJ-MOTIF
                   perform 7000-ECRIRE-REJET
               when TRX-CREDIT
                   perform 2210-CREDITER
               when other
                   perform 2220-DEBITER
           end-evaluate.

      *>   -------------------------------------------------------------
      *>   Credit: always accepted on an active account
      *>   -------------------------------------------------------------
       2210-CREDITER.
           add TRX-MONTANT to WS-CPT-SOLDE
               on size error
                   display "MAJCPT - BALANCE OVERFLOW ON "
                           TRX-NUM-COMPTE
                   perform 9900-ABANDON
           end-add
           add TRX-MONTANT to WS-TOT-CREDITS
           add TRX-MONTANT to WS-CUM-CREDITS
           perform 2290-ACCEPTER.

      *>   -------------------------------------------------------------
      *>   Debit: accepted only if the new balance stays above
      *>   minus the authorized overdraft
      *>   -------------------------------------------------------------
       2220-DEBITER.
           compute WS-SOLDE-PROJETE = WS-CPT-SOLDE - TRX-MONTANT
               on size error
                   display "MAJCPT - BALANCE OVERFLOW ON "
                           TRX-NUM-COMPTE
                   perform 9900-ABANDON
           end-compute
           compute WS-SOLDE-PLANCHER = 0 - WS-CPT-DECOUVERT-AUT
           if WS-SOLDE-PROJETE < WS-SOLDE-PLANCHER
               move "R03"                      to WS-REJ-CODE
               move "DEPASSEMENT DECOUVERT AUTORISE"
                                               to WS-REJ-MOTIF
               perform 7000-ECRIRE-REJET
           else
               move WS-SOLDE-PROJETE to WS-CPT-SOLDE
               add TRX-MONTANT to WS-TOT-DEBITS
               add TRX-MONTANT to WS-CUM-DEBITS
               perform 2290-ACCEPTER
           end-if.

      *>   -------------------------------------------------------------
      *>   Common end of an accepted movement: counter, date, trace
      *>   -------------------------------------------------------------
       2290-ACCEPTER.
           add 1 to WS-NB-TRX-ACCEPTEES
           move TRX-DATE       to WS-CPT-DATE-MAJ
           move TRX-MONTANT    to WS-MONTANT-AFF
           move WS-CPT-SOLDE   to WS-SOLDE-AFF
           display "OK     " TRX-NUM-COMPTE " " TRX-CODE " "
                   WS-MONTANT-AFF " SOLDE " WS-SOLDE-AFF.
       
      *>   -------------------------------------------------------------
      *>   Write the current transaction to the reject file and count
      *>   it under its reason code
      *>   -------------------------------------------------------------
       7000-ECRIRE-REJET.
           move TRX-RECORD     to REJ-TRANSACTION
           move WS-REJ-CODE    to REJ-CODE
           move WS-REJ-MOTIF   to REJ-MOTIF
           write REJ-RECORD
           if WS-FS-REJ not = "00"
               display "MAJCPT - WRITE REJETS FAILED, FS=" WS-FS-REJ
               perform 9900-ABANDON
           end-if
           add 1 to WS-NB-REJETS
      *>   "RO3" -> digits "03" -> table entry 3
           move WS-REJ-CODE(2:2) to WS-IDX
           add 1 to WS-NB-REJETS-CODE(WS-IDX)
           display "REJET  " TRX-NUM-COMPTE " " WS-REJ-CODE " "
                   WS-REJ-MOTIF.
      
      *>   -------------------------------------------------------------
      *>   Read next account; an unsorted master file is a fatal error
      *>   -------------------------------------------------------------
       8100-LIRE-COMPTE.
           read F-COMPTES
               at end
                   move HIGH-VALUES to WS-CLES-CPT
               not at end
                   add 1 to WS-NB-CPT-LUS
                   if CPT-NUM-COMPTE not > WS-CLES-CPT-PREC
                       display "MAJCPT - COMPTES NOT SORTED AT "
                           CPT-NUM-COMPTE
                       perform 9900-ABANDON
                   end-if
                   move CPT-NUM-COMPTE to  WS-CLES-CPT
                                           WS-CLES-CPT-PREC
                   move CPT-RECORD     to  WS-CPT-RECORD
                   add CPT-SOLDE       to  WS-TOT-SOLDES-INIT
      *>           New account: restart its statement totals
                   initialize WS-CUMULS-COMPTE
                   move CPT-SOLDE      to WS-CUM-SOLDE-INIT
           end-read.
      
      *>   -------------------------------------------------------------
      *>   Read next valid transaction; out of sequence records are
      *>   rejected (R06) and skipped without stopping the batch
      *>   -------------------------------------------------------------
       8200-LIRE-TRANSACTION.
           set WS-TRX-A-LIRE to true
           perform until WS-TRX-LUE
               read F-TRANSACTIONS
                   at end
                       move HIGH-VALUES to WS-CLES-TRX
                       set WS-TRX-LUE to true
                   not at end
                       add 1 to WS-NB-TRX-LUES
                       if TRX-RECORD(1:25) < WS-CLES-TRX-PREC
                           move "R06"                  to WS-REJ-CODE
                           move "RUPTURE DE SEQUENCE"  to WS-REJ-MOTIF
                           perform 7000-ECRIRE-REJET
                       else 
                           move TRX-RECORD(1:25)   to WS-CLES-TRX-PREC
                           move TRX-NUM-COMPTE     to WS-CLES-TRX
                           set WS-TRX-LUE to true
                       end-if
                   end-read
           end-perform.

      *>   -------------------------------------------------------------
      *>   End of run: accounting check, report, close, return code
      *>   -------------------------------------------------------------
       9000-FIN.
           perform 9100-CONTROLLER-EQUILIBRE
           perform 9200-EDITER-RAPPORT
           close F-COMPTES F-TRANSACTIONS F-COMPTES-MAJ F-REJETS
               F-RAPPORT F-RELEVES   
           evaluate true
               when WS-ECART not = 0
                   move 12 to RETURN-CODE
               when WS-NB-REJETS > 0
                   move 4 to RETURN-CODE
               when other
                   move 0 to RETURN-CODE
           end-evaluate.

      *>   -------------------------------------------------------------
      *>   Accounting balance: what the balances should be from the
      *>   movements must equal what was actually written, to the cent
      *>   -------------------------------------------------------------
       9100-CONTROLLER-EQUILIBRE.
           compute WS-TOT-SOLDES-ATTENDUS =
                   WS-TOT-SOLDES-INIT
                 + WS-TOT-CREDITS
                 - WS-TOT-DEBITS
                 - WS-TOT-AGIOS
           compute WS-ECART =
                   WS-TOT-SOLDES-FIN - WS-TOT-SOLDES-ATTENDUS.
      
      *>   -------------------------------------------------------------
      *>   Control report: each line is written to the file and shown
      *>   on the console
      *>   -------------------------------------------------------------
       9200-EDITER-RAPPORT.
      *>   Title with run date dd/mm/yyyy and time hh:mm:ss
           move function current-date to WS-DATE-SYSTEME
           string  WS-DS-JJ "/" WS-DS-MM "/" WS-DS-AAAA
                   delimited by size into WS-LT-DATE
           end-string
           string  WS-DS-HH ":" WS-DS-MN ":" WS-DS-SS
                   delimited by size into WS-LT-HEURE
           end-string
           move WS-LIGNE-TIRETS to RAP-LIGNE
           perform 9290-ECRIRE-LIGNE
           move WS-LIGNE-TITRE to RAP-LIGNE
           perform 9290-ECRIRE-LIGNE
           move WS-LIGNE-TIRETS to RAP-LIGNE
           perform 9290-ECRIRE-LIGNE

      *>   Volumes
           move "VOLUMETRIE" to WS-LS-TITRE
           perform 9210-ECRIRE-SECTION
           move "COMPTES LUS .........................................."
                                                   to WS-LC-LIBELLE
           move WS-NB-CPT-LUS                      to WS-LC-VALEUR
           perform 9220-ECRIRE-COMPTEUR
           move "COMPTES ECRITS ......................................."
                                                   to WS-LC-LIBELLE
           move WS-NB-CPT-ECRITS                   to WS-LC-VALEUR
           perform 9220-ECRIRE-COMPTEUR
           move "COMPTES DEBITES D'AGIOS .............................."
                                                   to WS-LC-LIBELLE
           move WS-NB-CPT-AGIOS                    to WS-LC-VALEUR
           perform 9220-ECRIRE-COMPTEUR
           move "TRANSACTIONS LUES ...................................."
                                                   to WS-LC-LIBELLE
           move WS-NB-TRX-LUES                     to WS-LC-VALEUR
           perform 9220-ECRIRE-COMPTEUR
           move "TRANSACTIONS ACCEPTEES ..............................."
                                                   to WS-LC-LIBELLE
           move WS-NB-TRX-ACCEPTEES                to WS-LC-VALEUR
           perform 9220-ECRIRE-COMPTEUR
           move "TRANSACTIONS REJETEES ................................"
                                                   to WS-LC-LIBELLE
           move WS-NB-REJETS                       to WS-LC-VALEUR
           perform 9220-ECRIRE-COMPTEUR

      *>   Rejects by reason, one line per table entry
           move "REJETS PAR MOTIF" to WS-LS-TITRE
           perform 9210-ECRIRE-SECTION
           perform varying WS-IDX from 1 by 1 until WS-IDX > 6
               move WS-LIB-MOTIF(WS-IDX)   to WS-LC-LIBELLE
               move WS-NB-REJETS-CODE(WS-IDX) to WS-LC-VALEUR
               perform 9220-ECRIRE-COMPTEUR
           end-perform

      *>   Customer statements by language
           move "RELEVES CLIENTS" to WS-LS-TITRE
           perform 9210-ECRIRE-SECTION
           move "RELEVES PRODUITS (COMPTES ACTIFS) ......"
                                                   to WS-LC-LIBELLE
           move WS-NB-RELEVES                      to WS-LC-VALEUR
           perform 9220-ECRIRE-COMPTEUR
           move "  DONT FRANCAIS (FR) ..................."
                                                   to WS-LC-LIBELLE
           move WS-NB-RELEVES-FR                   to WS-LC-VALEUR
           perform 9220-ECRIRE-COMPTEUR
           move "  DONT ANGLAIS (EN) ...................."
                                                   to WS-LC-LIBELLE
           move WS-NB-RELEVES-EN                   to WS-LC-VALEUR
           perform 9220-ECRIRE-COMPTEUR
           move "LANGUE ABSENTE OU INCONNUE ............."
                                                   to WS-LC-LIBELLE
           move WS-NB-LANGUE-DEFAUT                to WS-LC-VALEUR
           perform 9220-ECRIRE-COMPTEUR

      *>   Accounting balance check
           move "EQUILIBRE COMPTABLE" to WS-LS-TITRE
           perform 9210-ECRIRE-SECTION
           move "SOLDES INITIAUX ......................................"
                                                   to WS-LM-LIBELLE
           move WS-TOT-SOLDES-INIT                 to WS-LM-VALEUR
           perform 9230-ECRIRE-MONTANT
           move "+ CREDITS ACCEPTES ..................................."
                                                   to WS-LM-LIBELLE
           move WS-TOT-CREDITS                     to WS-LM-VALEUR
           perform 9230-ECRIRE-MONTANT
           move "- DEBITS ACCEPTES ...................................."
                                                   to WS-LM-LIBELLE
           move WS-TOT-DEBITS                      to WS-LM-VALEUR
           perform 9230-ECRIRE-MONTANT
           move "- AGIOS .............................................."
                                                   to WS-LM-LIBELLE
           move WS-TOT-AGIOS                       to WS-LM-VALEUR
           perform 9230-ECRIRE-MONTANT
           move "= SOLDES ATTENDUS ...................................."
                                                   to WS-LM-LIBELLE
           move WS-TOT-SOLDES-ATTENDUS             to WS-LM-VALEUR
           perform 9230-ECRIRE-MONTANT
           move "SOLDES FINAUX ECRITS ................................."
                                                   to WS-LM-LIBELLE
           move WS-TOT-SOLDES-FIN                  to WS-LM-VALEUR
           perform 9230-ECRIRE-MONTANT
           move "ECART ................................................"
                                                   to WS-LM-LIBELLE
           move WS-ECART                           to WS-LM-VALEUR
           perform 9230-ECRIRE-MONTANT

           move spaces to RAP-LIGNE
           perform 9290-ECRIRE-LIGNE
           if WS-ECART = 0
               move " STATUT : EQUILIBRE VERIFIE AU CENTIME PRES"
                                       to RAP-LIGNE
           else
               move 
                 " STATUT : DESEQUILIBRE COMPTABLE, ARRETE NON CERTIFIE"
                                       to RAP-LIGNE
           end-if
           perform 9290-ECRIRE-LIGNE
           move WS-LIGNE-TIRETS to RAP-LIGNE
           perform 9290-ECRIRE-LIGNE.

      *>   Blank line then section title
       9210-ECRIRE-SECTION.
           move spaces to RAP-LIGNE
           perform 9290-ECRIRE-LIGNE
           move WS-LIGNE-SECTION to RAP-LIGNE
           perform 9290-ECRIRE-LIGNE.

       9220-ECRIRE-COMPTEUR.
           move WS-LIGNE-COMPTEUR to RAP-LIGNE
           perform 9290-ECRIRE-LIGNE.

       9230-ECRIRE-MONTANT.
           move WS-LIGNE-MONTANT to RAP-LIGNE
           perform 9290-ECRIRE-LIGNE.

      *>   Single exit point for every report line
       9290-ECRIRE-LIGNE.
           write RAP-LIGNE
           if WS-FS-RAP not = "00"
               display "MAJCPT - WRITE RAPPORT FAILED, FS=" WS-FS-RAP
               perform 9900-ABANDON
           end-if
           display RAP-LIGNE.


      *>   -------------------------------------------------------------
      *>   Fatal error: stop the batch with a non zero return code
      *>   -------------------------------------------------------------
       9900-ABANDON.
           display "MAJCPT - ABNORMAL END"
           move 16 to RETURN-CODE
           stop run.
