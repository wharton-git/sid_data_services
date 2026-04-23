-- ┌─────────────────────────────────────────────────────────────┐
-- │  0. SCHÉMA DÉDIÉ                                            │
-- └─────────────────────────────────────────────────────────────┘

CREATE SCHEMA IF NOT EXISTS sid_fraude;
SET search_path TO sid_fraude, public;

-- ┌─────────────────────────────────────────────────────────────┐
-- │  1. NETTOYAGE (drop dans l'ordre inverse des FK)            │
-- └─────────────────────────────────────────────────────────────┘

DROP TABLE IF EXISTS sid_fraude.fait_transactions      CASCADE;
DROP TABLE IF EXISTS sid_fraude.dim_client             CASCADE;
DROP TABLE IF EXISTS sid_fraude.dim_temps              CASCADE;
DROP TABLE IF EXISTS sid_fraude.dim_marchand           CASCADE;
DROP TABLE IF EXISTS sid_fraude.dim_statut             CASCADE;
DROP TABLE IF EXISTS sid_fraude.stg_transactions       CASCADE;
DROP TABLE IF EXISTS sid_fraude.stg_clients            CASCADE;
DROP TABLE IF EXISTS sid_fraude.stg_blacklist          CASCADE;
DROP TABLE IF EXISTS sid_fraude.stg_historique_fraudes CASCADE;
DROP TABLE IF EXISTS sid_fraude.log_etl                CASCADE;

-- ┌─────────────────────────────────────────────────────────────┐
-- │  2. TABLES DE STAGING                                       │
-- │     Réplique exacte des fichiers sources (types VARCHAR)    │
-- │     pour absorber toutes les anomalies de format            │
-- └─────────────────────────────────────────────────────────────┘

-- STG_TRANSACTIONS ← transactions.csv
CREATE TABLE sid_fraude.stg_transactions (
    id_transaction        VARCHAR(20),
    id_client             VARCHAR(20),
    id_marchand           VARCHAR(20),
    nom_marchand          VARCHAR(150),
    categorie_marchand    VARCHAR(100),
    date_transaction      VARCHAR(30),       -- format hétérogène intentionnel
    montant               VARCHAR(30),       -- peut être vide ou négatif
    devise                VARCHAR(10),
    ville_achat           VARCHAR(100),
    ville_residence       VARCHAR(100),
    canal                 VARCHAR(20),
    flag_geo_anomalie     VARCHAR(5),
    flag_blacklist        VARCHAR(5),
    flag_montant_anormal  VARCHAR(5),
    flag_frequence_elevee VARCHAR(5),
    flag_horaire_suspect  VARCHAR(5),
    score_risque          VARCHAR(5),
    statut_transaction    VARCHAR(20),
    -- Colonnes de contrôle ETL
    stg_id                SERIAL,
    stg_source_fichier    VARCHAR(200),
    stg_date_chargement   TIMESTAMP         DEFAULT NOW(),
    stg_statut_traitement VARCHAR(20)       DEFAULT 'EN_ATTENTE',
    stg_message_erreur    TEXT
);

-- STG_CLIENTS ← clients.xlsx
CREATE TABLE sid_fraude.stg_clients (
    id_client             VARCHAR(20),
    nom                   VARCHAR(150),
    prenom                VARCHAR(100),
    date_naissance        VARCHAR(20),
    email                 VARCHAR(200),
    telephone             VARCHAR(40),
    ville_residence       VARCHAR(100),
    solde_moyen           VARCHAR(30),
    profil_risque         VARCHAR(20),
    date_creation         VARCHAR(20),
    statut_compte         VARCHAR(20),
    -- Colonnes de contrôle ETL
    stg_id                SERIAL,
    stg_source_fichier    VARCHAR(200),
    stg_date_chargement   TIMESTAMP         DEFAULT NOW(),
    stg_statut_traitement VARCHAR(20)       DEFAULT 'EN_ATTENTE',
    stg_message_erreur    TEXT
);

-- STG_BLACKLIST ← blacklist.txt
CREATE TABLE sid_fraude.stg_blacklist (
    type_entite           VARCHAR(20),       -- MARCHAND | CLIENT | IBAN
    id_entite             VARCHAR(100),
    nom_entite            VARCHAR(250),
    ville                 VARCHAR(100),
    motif                 VARCHAR(500),
    date_signalement      VARCHAR(20),
    source                VARCHAR(50),
    -- Colonnes de contrôle ETL
    stg_id                SERIAL,
    stg_source_fichier    VARCHAR(200),
    stg_date_chargement   TIMESTAMP         DEFAULT NOW(),
    stg_statut_traitement VARCHAR(20)       DEFAULT 'EN_ATTENTE'
);

-- STG_HISTORIQUE_FRAUDES ← historique_fraudes.csv
CREATE TABLE sid_fraude.stg_historique_fraudes (
    id_historique         VARCHAR(20),
    id_client             VARCHAR(20),
    nom_client            VARCHAR(250),
    id_marchand           VARCHAR(20),
    nom_marchand          VARCHAR(150),
    categorie_marchand    VARCHAR(100),
    date_fraude           VARCHAR(30),       -- format hétérogène intentionnel
    montant_transaction   VARCHAR(30),       -- peut être négatif
    devise                VARCHAR(10),
    ville_transaction     VARCHAR(100),
    ville_residence       VARCHAR(100),
    type_fraude           VARCHAR(60),
    score_risque          VARCHAR(5),
    montant_prejudice     VARCHAR(30),
    montant_recupere      VARCHAR(30),
    taux_recouvrement     VARCHAR(10),
    action_prise          VARCHAR(30),
    delai_detection       VARCHAR(10),
    signale_autorites     VARCHAR(5),
    commentaire           TEXT,
    -- Colonnes de contrôle ETL
    stg_id                SERIAL,
    stg_source_fichier    VARCHAR(200),
    stg_date_chargement   TIMESTAMP         DEFAULT NOW(),
    stg_statut_traitement VARCHAR(20)       DEFAULT 'EN_ATTENTE',
    stg_message_erreur    TEXT
);

-- LOG ETL (traçabilité des jobs)
CREATE TABLE sid_fraude.log_etl (
    log_id                SERIAL            PRIMARY KEY,
    job_nom               VARCHAR(100)      NOT NULL,
    job_etape             VARCHAR(100),
    date_debut            TIMESTAMP         DEFAULT NOW(),
    date_fin              TIMESTAMP,
    nb_lignes_lues        INTEGER           DEFAULT 0,
    nb_lignes_ok          INTEGER           DEFAULT 0,
    nb_lignes_rejetees    INTEGER           DEFAULT 0,
    statut                VARCHAR(20)       DEFAULT 'EN_COURS',
    message               TEXT
);

-- ┌─────────────────────────────────────────────────────────────┐
-- │  3. DIMENSIONS DU MODÈLE EN ÉTOILE                          │
-- └─────────────────────────────────────────────────────────────┘

-- ─── DIM_STATUT ──────────────────────────────────────────────
-- Dimension dégénérée : statuts possibles d'une transaction
CREATE TABLE sid_fraude.dim_statut (
    id_statut             SERIAL            PRIMARY KEY,
    code_statut           VARCHAR(20)       NOT NULL UNIQUE,
    libelle               VARCHAR(60)       NOT NULL,
    niveau_risque         SMALLINT          NOT NULL
                          CHECK (niveau_risque BETWEEN 0 AND 3),
    seuil_score_min       SMALLINT          NOT NULL,
    seuil_score_max       SMALLINT          NOT NULL,
    action_recommandee    VARCHAR(150),
    couleur_alerte        VARCHAR(10),       -- code HEX pour Power BI
    date_creation         TIMESTAMP         DEFAULT NOW()
);

-- ─── DIM_CLIENT ──────────────────────────────────────────────
-- SCD Type 1 (écrasement) - mise à jour des infos client
CREATE TABLE sid_fraude.dim_client (
    id_client             VARCHAR(20)       PRIMARY KEY,
    nom                   VARCHAR(150)      NOT NULL,
    prenom                VARCHAR(100),
    nom_complet           VARCHAR(250)      GENERATED ALWAYS AS (nom || ' ' || COALESCE(prenom, '')) STORED,
    date_naissance        DATE,
    age                   INTEGER,
    email                 VARCHAR(200),
    telephone             VARCHAR(40),
    ville_residence       VARCHAR(100)      NOT NULL,
    solde_moyen_mensuel   NUMERIC(15,2),
    profil_risque_base    VARCHAR(20)
                          CHECK (profil_risque_base IN ('FAIBLE','MOYEN','ELEVE')),
    date_creation_compte  DATE,
    statut_compte         VARCHAR(20)
                          CHECK (statut_compte IN ('ACTIF','SUSPENDU','CLOTURE')),
    en_blacklist          BOOLEAN           DEFAULT FALSE,
    date_blacklist        DATE,
    -- Métriques calculées (mises à jour par ETL)
    nb_transactions_total INTEGER           DEFAULT 0,
    nb_fraudes_total      INTEGER           DEFAULT 0,
    montant_fraude_total  NUMERIC(15,2)     DEFAULT 0,
    -- Audit ETL
    date_chargement       TIMESTAMP         DEFAULT NOW(),
    date_maj              TIMESTAMP         DEFAULT NOW(),
    source_fichier        VARCHAR(200)
);

-- ─── DIM_MARCHAND ────────────────────────────────────────────
-- SCD Type 2 pour la blacklist (historiser les changements)
CREATE TABLE sid_fraude.dim_marchand (
    id_marchand           VARCHAR(20)       NOT NULL,
    nom_marchand          VARCHAR(150)      NOT NULL,
    ville_marchand        VARCHAR(100),
    categorie             VARCHAR(100),
    en_blacklist          BOOLEAN           DEFAULT FALSE,
    date_blacklist        DATE,
    source_signalement    VARCHAR(80),
    motif_blacklist       TEXT,
    -- SCD Type 2
    version               SMALLINT          DEFAULT 1,
    date_debut_validite   DATE              DEFAULT CURRENT_DATE,
    date_fin_validite     DATE              DEFAULT '9999-12-31',
    est_courant           BOOLEAN           DEFAULT TRUE,
    -- Audit ETL
    date_chargement       TIMESTAMP         DEFAULT NOW(),
    source_fichier        VARCHAR(200),
    CONSTRAINT pk_dim_marchand PRIMARY KEY (id_marchand, version)
);

-- ─── DIM_TEMPS ───────────────────────────────────────────────
-- Calendrier complet 2022-2027 (peuplé par script séparé)
CREATE TABLE sid_fraude.dim_temps (
    id_temps              INTEGER           PRIMARY KEY,  -- format YYYYMMDD
    date_complete         DATE              NOT NULL UNIQUE,
    jour                  SMALLINT          NOT NULL CHECK (jour BETWEEN 1 AND 31),
    nom_jour              VARCHAR(15),                    -- 'Lundi', 'Mardi'...
    semaine_iso           SMALLINT          CHECK (semaine_iso BETWEEN 1 AND 53),
    mois                  SMALLINT          NOT NULL CHECK (mois BETWEEN 1 AND 12),
    nom_mois              VARCHAR(15),                    -- 'Janvier', 'Février'...
    trimestre             SMALLINT          CHECK (trimestre BETWEEN 1 AND 4),
    nom_trimestre         VARCHAR(10),                    -- 'T1 2024'...
    semestre              SMALLINT          CHECK (semestre BETWEEN 1 AND 2),
    annee                 SMALLINT          NOT NULL,
    est_weekend           BOOLEAN           DEFAULT FALSE,
    est_ferie_mg          BOOLEAN           DEFAULT FALSE, -- jours fériés Madagascar
    libelle_ferie         VARCHAR(80),
    nb_jours_dans_mois    SMALLINT,
    est_debut_mois        BOOLEAN           DEFAULT FALSE,
    est_fin_mois          BOOLEAN           DEFAULT FALSE
);

-- ┌─────────────────────────────────────────────────────────────┐
-- │  4. TABLE DE FAITS CENTRALE                                 │
-- │     FAIT_TRANSACTIONS — grain = 1 ligne par transaction     │
-- └─────────────────────────────────────────────────────────────┘

CREATE TABLE sid_fraude.fait_transactions (
    -- ── Clé primaire ────────────────────────────────────────
    id_transaction         VARCHAR(20)       PRIMARY KEY,

    -- ── Clés étrangères (liens vers les dimensions) ─────────
    id_client              VARCHAR(20)
                           REFERENCES sid_fraude.dim_client(id_client),
    id_temps               INTEGER
                           REFERENCES sid_fraude.dim_temps(id_temps),
    id_marchand            VARCHAR(20),       -- FK souple (SCD2 sur dim_marchand)
    id_statut              INTEGER
                           REFERENCES sid_fraude.dim_statut(id_statut),

    -- ── Mesures (faits numériques) ───────────────────────────
    montant                NUMERIC(15,2)      NOT NULL CHECK (montant > 0),
    devise                 VARCHAR(10)        DEFAULT 'MGA',
    montant_eur            NUMERIC(15,4),     -- converti pour reporting (1 EUR ≈ 4900 MGA)

    -- ── Dimensions dégénérées (attributs de la transaction) ──
    ville_achat            VARCHAR(100),
    canal                  VARCHAR(20),
    heure_transaction      SMALLINT,          -- 0-23, pour analyse horaire
    jour_semaine_num       SMALLINT,          -- 1=Lun, 7=Dim

    -- ── Flags de détection (règles R1 à R5) ─────────────────
    flag_geo_anomalie      BOOLEAN            DEFAULT FALSE,  -- R1
    flag_blacklist         BOOLEAN            DEFAULT FALSE,  -- R2
    flag_montant_anormal   BOOLEAN            DEFAULT FALSE,  -- R3
    flag_frequence_elevee  BOOLEAN            DEFAULT FALSE,  -- R4
    flag_horaire_suspect   BOOLEAN            DEFAULT FALSE,  -- R5

    -- ── Score et résultat de détection ──────────────────────
    score_risque           SMALLINT           DEFAULT 0
                           CHECK (score_risque BETWEEN 0 AND 100),
    score_detail           VARCHAR(50),       -- ex: 'R1:40 R2:50 R3:0 R4:0 R5:0'
    flag_fraude            BOOLEAN            DEFAULT FALSE,
    nb_flags_actifs        SMALLINT           DEFAULT 0,

    -- ── Données historiques de référence ────────────────────
    montant_moyen_client   NUMERIC(15,2),     -- moyenne client au moment de la txn
    ratio_montant          NUMERIC(8,4),      -- montant / montant_moyen_client

    -- ── Audit ETL ────────────────────────────────────────────
    date_chargement        TIMESTAMP          DEFAULT NOW(),
    date_maj               TIMESTAMP          DEFAULT NOW(),
    source_fichier         VARCHAR(200),
    version_etl            VARCHAR(20)        DEFAULT '1.0'
);

-- ┌─────────────────────────────────────────────────────────────┐
-- │  5. DONNÉES DE RÉFÉRENCE — DIM_STATUT                       │
-- └─────────────────────────────────────────────────────────────┘

INSERT INTO sid_fraude.dim_statut
    (code_statut, libelle, niveau_risque, seuil_score_min, seuil_score_max, action_recommandee, couleur_alerte)
VALUES
    ('NORMAL',       'Transaction normale',          0,   0,  29, 'Aucune action requise',                       '#2ECC71'),
    ('SUSPECT',      'Transaction suspecte',         1,  30,  59, 'Mise en surveillance passive',                '#F39C12'),
    ('RISQUE_ELEVE', 'Risque élevé confirmé',        2,  60,  79, 'Vérification manuelle obligatoire sous 24h',  '#E67E22'),
    ('FRAUDULEUX',   'Fraude probable détectée',     3,  80, 100, 'Blocage automatique + alerte immédiate',      '#E74C3C');

-- ┌─────────────────────────────────────────────────────────────┐
-- │  6. INDEX POUR PERFORMANCES ANALYTIQUES                     │
-- └─────────────────────────────────────────────────────────────┘

-- Index sur la table de faits
CREATE INDEX idx_fait_client    ON sid_fraude.fait_transactions(id_client);
CREATE INDEX idx_fait_temps     ON sid_fraude.fait_transactions(id_temps);
CREATE INDEX idx_fait_marchand  ON sid_fraude.fait_transactions(id_marchand);
CREATE INDEX idx_fait_score     ON sid_fraude.fait_transactions(score_risque DESC);
CREATE INDEX idx_fait_fraude    ON sid_fraude.fait_transactions(flag_fraude)
                                  WHERE flag_fraude = TRUE;
CREATE INDEX idx_fait_statut    ON sid_fraude.fait_transactions(id_statut);
CREATE INDEX idx_fait_canal     ON sid_fraude.fait_transactions(canal);
CREATE INDEX idx_fait_date_chg  ON sid_fraude.fait_transactions(date_chargement);

-- Index sur les dimensions
CREATE INDEX idx_client_ville   ON sid_fraude.dim_client(ville_residence);
CREATE INDEX idx_client_risque  ON sid_fraude.dim_client(profil_risque_base);
CREATE INDEX idx_client_bl      ON sid_fraude.dim_client(en_blacklist)
                                  WHERE en_blacklist = TRUE;
CREATE INDEX idx_march_bl       ON sid_fraude.dim_marchand(en_blacklist)
                                  WHERE en_blacklist = TRUE;
CREATE INDEX idx_march_courant  ON sid_fraude.dim_marchand(id_marchand)
                                  WHERE est_courant = TRUE;
CREATE INDEX idx_temps_date     ON sid_fraude.dim_temps(date_complete);
CREATE INDEX idx_temps_annee    ON sid_fraude.dim_temps(annee, mois);

-- Index sur le staging
CREATE INDEX idx_stg_txn_id     ON sid_fraude.stg_transactions(id_transaction);
CREATE INDEX idx_stg_txn_statut ON sid_fraude.stg_transactions(stg_statut_traitement);
CREATE INDEX idx_stg_cli_id     ON sid_fraude.stg_clients(id_client);
CREATE INDEX idx_stg_bl_id      ON sid_fraude.stg_blacklist(id_entite);

-- ┌─────────────────────────────────────────────────────────────┐
-- │  7. VUES ANALYTIQUES POWER BI                               │
-- └─────────────────────────────────────────────────────────────┘

-- Vue principale enrichie (jointure complète étoile)
CREATE OR REPLACE VIEW sid_fraude.v_transactions_enrichies AS
SELECT
    ft.id_transaction,
    -- Client
    dc.id_client,
    dc.nom_complet                          AS client_nom_complet,
    dc.ville_residence,
    dc.profil_risque_base,
    dc.age                                  AS client_age,
    dc.en_blacklist                         AS client_en_blacklist,
    -- Marchand
    dm.id_marchand,
    dm.nom_marchand,
    dm.categorie,
    dm.en_blacklist                         AS marchand_en_blacklist,
    -- Temps
    dt.date_complete                        AS date_transaction,
    dt.annee,
    dt.mois,
    dt.nom_mois,
    dt.trimestre,
    dt.nom_trimestre,
    dt.nom_jour,
    dt.est_weekend,
    -- Transaction
    ft.montant,
    ft.montant_eur,
    ft.devise,
    ft.ville_achat,
    ft.canal,
    ft.heure_transaction,
    -- Flags
    ft.flag_geo_anomalie,
    ft.flag_blacklist,
    ft.flag_montant_anormal,
    ft.flag_frequence_elevee,
    ft.flag_horaire_suspect,
    ft.nb_flags_actifs,
    ft.score_risque,
    ft.score_detail,
    ft.flag_fraude,
    -- Statut
    ds.code_statut,
    ds.libelle                              AS statut_libelle,
    ds.niveau_risque,
    ds.action_recommandee,
    ds.couleur_alerte,
    -- Ratio
    ft.montant_moyen_client,
    ft.ratio_montant
FROM sid_fraude.fait_transactions    ft
JOIN sid_fraude.dim_client   dc ON ft.id_client   = dc.id_client
JOIN sid_fraude.dim_temps    dt ON ft.id_temps    = dt.id_temps
JOIN sid_fraude.dim_marchand dm ON ft.id_marchand = dm.id_marchand
                               AND dm.est_courant = TRUE
JOIN sid_fraude.dim_statut   ds ON ft.id_statut   = ds.id_statut;

-- Vue alertes urgentes (score >= 80)
CREATE OR REPLACE VIEW sid_fraude.v_alertes_urgentes AS
SELECT
    id_transaction,
    client_nom_complet,
    ville_residence,
    nom_marchand,
    categorie,
    montant,
    ville_achat,
    canal,
    heure_transaction,
    score_risque,
    score_detail,
    nb_flags_actifs,
    statut_libelle,
    action_recommandee,
    date_transaction,
    annee, mois
FROM sid_fraude.v_transactions_enrichies
WHERE score_risque >= 80
ORDER BY score_risque DESC, montant DESC;

-- Vue KPI mensuel
CREATE OR REPLACE VIEW sid_fraude.v_kpi_mensuel AS
SELECT
    annee,
    mois,
    nom_mois,
    nom_trimestre,
    COUNT(*)                                                            AS total_transactions,
    SUM(CASE WHEN flag_fraude THEN 1 ELSE 0 END)                       AS nb_fraudes,
    SUM(CASE WHEN flag_fraude THEN montant ELSE 0 END)                 AS montant_fraude_mga,
    ROUND(SUM(CASE WHEN flag_fraude THEN 1 ELSE 0 END)::NUMERIC
          / NULLIF(COUNT(*), 0) * 100, 2)                              AS taux_fraude_pct,
    ROUND(AVG(score_risque), 1)                                        AS score_risque_moyen,
    SUM(CASE WHEN flag_geo_anomalie THEN 1 ELSE 0 END)                 AS nb_anomalie_geo,
    SUM(CASE WHEN flag_blacklist THEN 1 ELSE 0 END)                    AS nb_blacklist,
    SUM(CASE WHEN flag_montant_anormal THEN 1 ELSE 0 END)              AS nb_montant_anormal
FROM sid_fraude.v_transactions_enrichies
GROUP BY annee, mois, nom_mois, nom_trimestre
ORDER BY annee, mois;

-- Vue top clients à risque
CREATE OR REPLACE VIEW sid_fraude.v_top_clients_risque AS
SELECT
    dc.id_client,
    dc.nom_complet,
    dc.ville_residence,
    dc.profil_risque_base,
    dc.en_blacklist,
    COUNT(ft.id_transaction)                                            AS nb_transactions,
    SUM(CASE WHEN ft.flag_fraude THEN 1 ELSE 0 END)                    AS nb_fraudes,
    ROUND(SUM(CASE WHEN ft.flag_fraude THEN 1 ELSE 0 END)::NUMERIC
          / NULLIF(COUNT(*), 0) * 100, 1)                              AS taux_fraude_client_pct,
    ROUND(AVG(ft.score_risque), 1)                                     AS score_moyen,
    MAX(ft.score_risque)                                               AS score_max,
    SUM(ft.montant)                                                    AS montant_total_mga
FROM sid_fraude.dim_client dc
JOIN sid_fraude.fait_transactions ft ON dc.id_client = ft.id_client
GROUP BY dc.id_client, dc.nom_complet, dc.ville_residence,
         dc.profil_risque_base, dc.en_blacklist
HAVING SUM(CASE WHEN ft.flag_fraude THEN 1 ELSE 0 END) > 0
ORDER BY nb_fraudes DESC, score_moyen DESC;

-- Vue top marchands suspects
CREATE OR REPLACE VIEW sid_fraude.v_top_marchands_suspects AS
SELECT
    dm.id_marchand,
    dm.nom_marchand,
    dm.categorie,
    dm.ville_marchand,
    dm.en_blacklist,
    COUNT(ft.id_transaction)                                            AS nb_transactions,
    SUM(CASE WHEN ft.flag_fraude THEN 1 ELSE 0 END)                    AS nb_fraudes,
    ROUND(AVG(ft.score_risque), 1)                                     AS score_moyen,
    SUM(ft.montant)                                                    AS montant_total_mga
FROM sid_fraude.dim_marchand dm
JOIN sid_fraude.fait_transactions ft ON dm.id_marchand = ft.id_marchand
WHERE dm.est_courant = TRUE
GROUP BY dm.id_marchand, dm.nom_marchand, dm.categorie,
         dm.ville_marchand, dm.en_blacklist
ORDER BY nb_fraudes DESC, score_moyen DESC;

-- ┌─────────────────────────────────────────────────────────────┐
-- │  8. FONCTIONS UTILITAIRES ETL                               │
-- └─────────────────────────────────────────────────────────────┘

-- Fonction : normaliser une date en VARCHAR → DATE
CREATE OR REPLACE FUNCTION sid_fraude.parse_date_flexible(p_date VARCHAR)
RETURNS DATE AS $$
BEGIN
    -- Essai format ISO : YYYY-MM-DD ou YYYY-MM-DD HH:MM:SS
    BEGIN RETURN p_date::DATE; EXCEPTION WHEN OTHERS THEN NULL; END;
    -- Essai format FR  : DD/MM/YYYY
    BEGIN RETURN TO_DATE(p_date, 'DD/MM/YYYY'); EXCEPTION WHEN OTHERS THEN NULL; END;
    -- Essai format FR  : DD-MM-YYYY
    BEGIN RETURN TO_DATE(p_date, 'DD-MM-YYYY'); EXCEPTION WHEN OTHERS THEN NULL; END;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql IMMUTABLE;

-- Fonction : calculer le score de risque
CREATE OR REPLACE FUNCTION sid_fraude.calcul_score_risque(
    p_flag_geo      BOOLEAN,
    p_flag_bl       BOOLEAN,
    p_flag_montant  BOOLEAN,
    p_flag_freq     BOOLEAN,
    p_flag_horaire  BOOLEAN
) RETURNS SMALLINT AS $$
DECLARE
    v_score INTEGER := 0;
BEGIN
    IF p_flag_geo     THEN v_score := v_score + 40; END IF;  -- R1
    IF p_flag_bl      THEN v_score := v_score + 50; END IF;  -- R2
    IF p_flag_montant THEN v_score := v_score + 30; END IF;  -- R3
    IF p_flag_freq    THEN v_score := v_score + 20; END IF;  -- R4
    IF p_flag_horaire THEN v_score := v_score + 10; END IF;  -- R5
    RETURN LEAST(v_score, 100)::SMALLINT;
END;
$$ LANGUAGE plpgsql IMMUTABLE;

-- Fonction : obtenir id_statut depuis score
CREATE OR REPLACE FUNCTION sid_fraude.get_statut_from_score(p_score SMALLINT)
RETURNS INTEGER AS $$
BEGIN
    RETURN (
        SELECT id_statut FROM sid_fraude.dim_statut
        WHERE p_score BETWEEN seuil_score_min AND seuil_score_max
        LIMIT 1
    );
END;
$$ LANGUAGE plpgsql STABLE;

-- ┌─────────────────────────────────────────────────────────────┐
-- │  9. CONFIRMATION                                             │
-- └─────────────────────────────────────────────────────────────┘

SELECT
    schemaname,
    tablename,
    tableowner
FROM pg_tables
WHERE schemaname = 'sid_fraude'
ORDER BY tablename;
