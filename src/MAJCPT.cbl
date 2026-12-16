      *>   =============================================================
      *>   MAJCPT - Nightly account update batch
      *>   Matches the account master file with the daily transaction
      *>   file (both sorted on account number), writes the updated
      *>   master file and the rejected transactions.
      *>   Step 2: file matching skeleton (business rules in step 3).
      *>   Step 3: business rules and balance update (agios in step 4).
      *>   =============================================================
       identification division.
       program-id. MAJCPT.

       environment division.
       input-output section.
       file-control.
      *>   Input: account master file, sorted by account number
           select F-COMPTES
               assign to "data/comptes.dat"
               organization is line sequential
               file status is WS-FS-CPT.
      *>   Input: daily transactions, sorted by account, date, time
           select F-TRANSACTIONS
               assign to "data/transactions.dat"
               organization is line sequential
               file status is WS-FS-TRX.
      *>   Output: updated account master file
           select F-COMPTES-MAJ
               assign to "data/out/comptes-maj.dat"
               organization is line sequential
               file status is WS-FS-MAJ.
      *>   Output: rejected transactions
           select F-REJETS
               assign to "data/out/rejets.dat"
               organization is line sequential
               file status is WS-FS-REJ.
       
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

       working-storage section.
      *> File status of every file ("00" = OK, "10" = end of file)
       01  WS-FILE-STATUS.
           05  WS-FS-CPT           PIC X(02) VALUE SPACES.
           05  WS-FS-TRX           PIC X(02) VALUE SPACES.
           05  WS-FS-MAJ           PIC X(02) VALUE SPACES.
           05  WS-FS-REJ           PIC X(02) VALUE SPACES.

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
           05 WS-NB-CPT-LUS            PIC 9(07) VALUE 0.
           05 WS-NB-CPT-ECRITS         PIC 9(07) VALUE 0.
           05 WS-NB-TRX-LUES           PIC 9(07) VALUE 0.
           05 WS-NB-TRX-TRAITEES       PIC 9(07) VALUE 0.
           05 WS-NB-TRX-ACCEPTEES      PIC 9(07) VALUE 0.
           05 WS-NB-REJETS             PIC 9(07) VALUE 0.

      *>   Accepted movements totals, used for the accounting check
       01  WS-TOTAUX.
           05 WS-TOT-CREDITS           PIC S9(13)V99 VALUE 0.
           05 WS-TOT-DEBITS            PIC S9(13)V99 VALUE 0.

      *>   Work fields for the overdraft check
       01  WS-CALCULS.
      *>       Balance if the debit were applied
           05 WS-SOLDE-PROJETE          PIC S9(11)V99 VALUE 0.
      *>       Lowest balance allowed: minus the authorized overdraft
           05 WS-SOLDE-PLANCHER        PIC S9(11)V99 VALUE 0.

      *>   Edited fields for display (sign, decimal point)
       01  WS-AFFICHAGE.
           05 WS-MONTANT-AFF           PIC -(12)9.99.
           05 WS-SOLDE-AFF             PIC -(12)9.99.

       procedure division.
      *>   ----------------------------------------------------------------
      *>   Main flow: init, matching loop until both files are exhausted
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
      *>   Write the account in its final state to the new master file
      *>   -------------------------------------------------------------
       2100-ECRIRE-COMPTE.
           move WS-CPT-RECORD to MAJ-RECORD
           write MAJ-RECORD
           if WS-FS-MAJ not = "00"
               display "MAJCPT - WRITE COMPTES-MAJ FAILED, FS="
                       WS-FS-MAJ
                   perform 9900-ABANDON
           end-if
           add 1 to WS-NB-CPT-ECRITS.

      *>   --------------------------------------------------------------
      *>   Apply one transaction to the current account
      *>   Step 2: trace only, checks and balance update come in step 3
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
      *>   Write the current transaction to the reject file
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
      *>   Close files and display run statistics
      *>   -------------------------------------------------------------
       9000-FIN.
           close F-COMPTES F-TRANSACTIONS F-COMPTES-MAJ F-REJETS
           display "--------------------------------------------"
           display "COMPTES LUS            : " WS-NB-CPT-LUS
           display "COMPTES ECRITS         : " WS-NB-CPT-ECRITS
           display "TRANSACTIONS LUES      : " WS-NB-TRX-LUES
           display "TRANSACTIONS TRAITEES  : " WS-NB-TRX-TRAITEES
           display "TRANSACTIONS ACCEPTEES : " WS-NB-TRX-ACCEPTEES
           display "REJETS                 : " WS-NB-REJETS.
           move WS-TOT-CREDITS to WS-MONTANT-AFF
           display "TOTAL CREDITS          : " WS-MONTANT-AFF
           move WS-TOT-DEBITS to WS-MONTANT-AFF
           display "TOTAL DEBITS           : " WS-MONTANT-AFF.

      *>   -------------------------------------------------------------
      *>   Fatal error: stop the batch with a non zero return code
      *>   -------------------------------------------------------------
       9900-ABANDON.
           display "MAJCPT - ABNORMAL END"
           move 16 to RETURN-CODE
           stop run.
