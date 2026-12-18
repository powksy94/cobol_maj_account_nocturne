# Batch nocturne de mise à jour des comptes bancaires (COBOL)

Programme batch COBOL qui simule l'arrêté comptable nocturne d'une banque de détail.
Il croise le fichier des comptes clients avec les transactions de la journée, applique
les règles de gestion, calcule les agios, isole les opérations en anomalie et édite
un rapport de contrôle dont l'équilibre est vérifié au centime près.

Projet d'apprentissage du COBOL, compilé avec GnuCOBOL.

## Fonctionnalités

- **Rapprochement de fichiers triés (balance line)** : lecture séquentielle en parallèle
  des deux fichiers, en une seule passe, sans charger les données en mémoire.
- **Contrôles de gestion** : compte inexistant ou clôturé, code opération invalide,
  montant nul ou non numérique, dépassement du découvert autorisé.
- **Traçabilité** : chaque transaction rejetée est écrite avec son code et son motif,
  sans interrompre le traitement.
- **Agios** : calculés sur le solde débiteur de fin de journée, arrondis au centime.
- **Contrôle d'équilibre comptable** : les soldes finaux écrits doivent être égaux aux
  soldes initiaux + crédits - débits - agios.
- **Rapport de contrôle** : volumétrie, rejets par motif, relevés par langue,
  équilibre comptable.
- **Relevés clients multilingues** : un enregistrement de données par compte actif,
  dans la langue du client (`FR` ou `EN`), destiné à l'outil d'éditique qui met en
  forme le relevé. Une langue absente ou inconnue prend la langue par défaut de la
  banque (`FR`) et elle est comptée dans le rapport.
- **Codes retour** exploitables par un ordonnanceur de chaîne batch.

## Flux de traitement

```
data/comptes.dat ───────┐                    ┌──> data/out/comptes-maj.dat
  (soldes de la veille) │                    │      (nouveaux soldes)
                        │                    ├──> data/out/rejets.dat
                        ├──> MAJCPT ─────────┤      (opérations refusées)
data/transactions.dat ──┘                    ├──> data/out/releves.dat
  (opérations du jour)                       │      (données des relevés clients)
                                             └──> data/out/rapport.txt
                                                    (rapport de contrôle)
```

## Structure du projet

```
.
├── build.sh              compile et exécute le batch
├── copy/                 copybooks (description des enregistrements)
│   ├── CPTREC.cpy        compte client
│   ├── TRXREC.cpy        transaction
│   ├── REJREC.cpy        rejet
│   └── RELREC.cpy        données de relevé client
├── data/                 jeux de données en entrée
│   ├── comptes.dat       jeu nominal
│   ├── transactions.dat
│   └── test/             jeux de test des cas limites
│       ├── comptes-non-trie.dat
│       └── transactions-vide.dat
└── src/
    └── MAJCPT.cbl        programme principal
```

Les dossiers `bin/` (exécutable) et `data/out/` (fichiers produits) sont créés par
`build.sh` et ne sont pas versionnés.

## Prérequis

- [GnuCOBOL](https://gnucobol.sourceforge.io/) 3.1 ou plus récent
- Un environnement Linux : Linux, macOS ou WSL sous Windows

Sous Ubuntu ou WSL :

```bash
sudo apt install gnucobol
```

## Compilation et exécution

Depuis la racine du projet :

```bash
chmod +x build.sh   # une seule fois
./build.sh          # compile puis exécute
./build.sh build    # compile seulement
```

### Affectation des fichiers

Le programme ne contient aucun chemin : il ne connaît que des **noms logiques**
(`ASSIGN TO COMPTES`). À l'exécution, GnuCOBOL lit le vrai chemin dans la variable
d'environnement `DD_<nom>`, comme une carte `DD` du JCL sur mainframe. Le même
exécutable traite ainsi des données de test ou de production sans recompilation.

| Nom logique | Variable | Chemin par défaut (`build.sh`) |
|---|---|---|
| `COMPTES` | `DD_COMPTES` | `data/comptes.dat` |
| `TRANSAC` | `DD_TRANSAC` | `data/transactions.dat` |
| `COMPTMAJ` | `DD_COMPTMAJ` | `data/out/comptes-maj.dat` |
| `REJETS` | `DD_REJETS` | `data/out/rejets.dat` |
| `RAPPORT` | `DD_RAPPORT` | `data/out/rapport.txt` |
| `RELEVES` | `DD_RELEVES` | `data/out/releves.dat` |

`build.sh` garde toute variable déjà définie, ce qui permet de remplacer un fichier
au lancement.

### Jeux de test

```bash
./build.sh                                              # jeu nominal, code retour 4
DD_COMPTES=data/test/comptes-non-trie.dat ./build.sh    # comptes mal triés, code retour 16
DD_TRANSAC=data/test/transactions-vide.dat ./build.sh   # aucune transaction, code retour 0
```

### Équivalent manuel

```bash
mkdir -p bin data/out
cobc -x -free -I copy -o bin/majcpt src/MAJCPT.cbl
export DD_COMPTES=data/comptes.dat DD_TRANSAC=data/transactions.dat
export DD_COMPTMAJ=data/out/comptes-maj.dat DD_REJETS=data/out/rejets.dat
export DD_RAPPORT=data/out/rapport.txt DD_RELEVES=data/out/releves.dat
./bin/majcpt
```

Sans ces variables, le programme ne trouve pas ses fichiers et s'arrête avec le
code retour 16 (`OPEN COMPTES FAILED, FS=35`). Les chemins par défaut sont relatifs :
lancer le programme depuis la racine du projet.

## Formats des fichiers

Fichiers texte à largeur fixe, un enregistrement par ligne (`LINE SEQUENTIAL`).
Les montants sont stockés sans virgule : les deux derniers chiffres sont les centimes.

### Compte (`CPTREC`, 80 caractères), trié par numéro de compte

| Positions | Champ | Format | Exemple |
|---|---|---|---|
| 1-11 | Numéro de compte | `X(11)` | `10000000005` |
| 12-41 | Nom du client | `X(30)` | `PETIT CLAIRE` |
| 42 | Statut (`A` actif, `C` clôturé) | `X(01)` | `A` |
| 43-56 | Solde signé | `S9(11)V99`, signe en tête | `-0000000030000` = -300,00 |
| 57-65 | Découvert autorisé | `9(07)V99` | `000100000` = 1 000,00 |
| 66-69 | Taux annuel des agios (%) | `9(02)V99` | `1800` = 18 % |
| 70-77 | Date de dernière mise à jour | `AAAAMMJJ` | `20261213` |
| 78-79 | Langue du client (`FR`, `EN`, espaces = non renseignée) | `X(02)` | `FR` |
| 80 | Réserve | `X(01)` | |

### Transaction (`TRXREC`, 80 caractères), triée par compte, date et heure

| Positions | Champ | Format | Exemple |
|---|---|---|---|
| 1-11 | Numéro de compte | `X(11)` | `10000000001` |
| 12-19 | Date | `AAAAMMJJ` | `20261214` |
| 20-25 | Heure | `HHMMSS` | `081512` |
| 26-27 | Code opération | `X(02)` | `CB` |
| 28-38 | Montant (non signé) | `9(09)V99` | `00000004590` = 45,90 |
| 39-68 | Libellé | `X(30)` | `CARREFOUR MARKET` |
| 69-80 | Référence | `X(12)` | `CB2612140001` |

Codes opération : `CB` paiement carte, `VE` virement émis, `PR` prélèvement,
`FR` frais (débits) ; `VR` virement reçu (crédit).

### Rejet (`REJREC`, 120 caractères)

Image complète de la transaction (80 caractères), suivie du code rejet (3) et du motif (37).

### Relevé (`RELREC`, 120 caractères), un par compte actif

Données seules, sans texte : l'outil d'éditique choisit le modèle de relevé
correspondant à la langue et y place les valeurs.

| Positions | Champ | Format | Exemple |
|---|---|---|---|
| 1-11 | Numéro de compte | `X(11)` | `10000000002` |
| 12-41 | Nom du client | `X(30)` | `MARTIN SOPHIE` |
| 42-43 | Langue du relevé | `X(02)` | `EN` |
| 44-51 | Date de l'arrêté | `AAAAMMJJ` | `20261218` |
| 52-65 | Solde initial signé | `S9(11)V99`, signe en tête | `+0000000020000` = 200,00 |
| 66-78 | Total des crédits acceptés | `9(11)V99` | `0000000003000` = 30,00 |
| 79-91 | Total des débits acceptés | `9(11)V99` | `0000000000000` |
| 92-102 | Agios | `9(09)V99` | `00000000000` |
| 103-116 | Solde final signé | `S9(11)V99`, signe en tête | `+0000000023000` = 230,00 |
| 117-120 | Réserve | `X(04)` | |

Un compte clôturé ne produit pas de relevé.

## Règles de gestion

Les contrôles sont appliqués dans cet ordre ; le premier qui échoue rejette la transaction.

| Code | Motif | Règle |
|---|---|---|
| R01 | Compte inexistant | Aucun compte ne porte ce numéro |
| R02 | Compte clôturé | Le compte n'est pas actif |
| R04 | Code opération invalide | Code absent de la liste |
| R05 | Montant nul ou non numérique | Le montant doit être numérique et non nul |
| R03 | Dépassement du découvert | Le débit ferait passer le solde sous le découvert autorisé |
| R06 | Rupture de séquence | Transaction mal placée dans le tri du fichier |

**Agios** : calculés une fois par compte, sur le solde débiteur de fin de journée.

```
agios = |solde| x taux annuel / 100 / 365, arrondis au centime
```

**Erreurs fatales** : un fichier comptes mal trié, un dépassement de capacité sur un
montant ou une erreur d'entrée-sortie arrêtent le batch avec le code retour 16.

## Codes retour

| Code | Signification |
|---|---|
| 0 | Traitement correct, aucun rejet |
| 4 | Traitement correct, des rejets sont à traiter |
| 12 | Déséquilibre comptable : l'arrêté n'est pas certifié |
| 16 | Arrêt anormal (fichier, tri, dépassement de capacité) |

## Exemple de rapport

Le jeu de test fourni couvre chaque cas de rejet ; l'exécution se termine avec le code retour 4.

```
================================================================================
MAJCPT - ARRETE COMPTABLE NOCTURNE      EDITE LE 18/12/2026 A 15:54:24
================================================================================

 VOLUMETRIE
   COMPTES LUS ............................      5
   COMPTES ECRITS .........................      5
   COMPTES DEBITES D'AGIOS ................      2
   TRANSACTIONS LUES ......................     14
   TRANSACTIONS ACCEPTEES .................      6
   TRANSACTIONS REJETEES ..................      8

 REJETS PAR MOTIF
   R01 COMPTE INEXISTANT .........               2
   R02 COMPTE CLOTURE ............               1
   R03 DEPASSEMENT DECOUVERT .....               2
   R04 CODE OPERATION INVALIDE ...               1
   R05 MONTANT NUL OU NON NUM ....               1
   R06 RUPTURE DE SEQUENCE .......               1

 RELEVES CLIENTS
   RELEVES PRODUITS (COMPTES ACTIFS) ......      4
     DONT FRANCAIS (FR) ...................      2
     DONT ANGLAIS (EN) ....................      2
   LANGUE ABSENTE OU INCONNUE .............      1

 EQUILIBRE COMPTABLE
   SOLDES INITIAUX ........................           1450.00
   + CREDITS ACCEPTES .....................           2130.00
   - DEBITS ACCEPTES ......................           1143.90
   - AGIOS ................................              0.23
   = SOLDES ATTENDUS ......................           2435.87
   SOLDES FINAUX ECRITS ...................           2435.87
   ECART ..................................              0.00

 STATUT : EQUILIBRE VERIFIE AU CENTIME PRES
================================================================================
```

Le compte `10000000005` n'a pas de langue : son relevé est produit en français et
le batch affiche `LANGUE 10000000005 CODE '  ' INCONNU, FR PAR DEFAUT`.

## Points techniques

- **Noms de fichiers logiques** : `ASSIGN TO <nom>` et variables `DD_<nom>`,
  l'équivalent des cartes `DD` du JCL.
- **Copybooks paramétrés** : `CPTREC` sert pour le fichier lu, le fichier écrit et la
  zone de travail, grâce à `COPY ... REPLACING ==:PFX:== BY ==...==`.
- **Arithmétique décimale exacte** : montants en `PIC 9V99`, calculs protégés par
  `ON SIZE ERROR`, arrondi explicite avec `ROUNDED`.
- **Fins de ligne** : `.gitattributes` force les fins de ligne LF sur les scripts et
  les fichiers de données, lus sous Linux.
- **Séparation données / présentation** : le batch ne produit aucun texte de relevé,
  seulement des données et un code langue. La traduction relève de l'outil
  d'éditique, comme dans les systèmes bancaires réels.
- **Niveaux 88 de validation** : `LANGUE-CONNUE VALUES "FR" "EN"` teste en une
  condition qu'un code fait partie des langues gérées.