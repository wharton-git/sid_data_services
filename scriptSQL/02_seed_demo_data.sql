SET search_path TO sid_fraude, public;

INSERT INTO sid_fraude.dim_temps (
    id_temps,
    date_complete,
    jour,
    nom_jour,
    semaine_iso,
    mois,
    nom_mois,
    trimestre,
    nom_trimestre,
    semestre,
    annee,
    est_weekend,
    est_ferie_mg,
    libelle_ferie,
    nb_jours_dans_mois,
    est_debut_mois,
    est_fin_mois
)
SELECT
    TO_CHAR(d::date, 'YYYYMMDD')::INTEGER,
    d::date,
    EXTRACT(DAY FROM d)::SMALLINT,
    CASE EXTRACT(ISODOW FROM d)
        WHEN 1 THEN 'Lundi'
        WHEN 2 THEN 'Mardi'
        WHEN 3 THEN 'Mercredi'
        WHEN 4 THEN 'Jeudi'
        WHEN 5 THEN 'Vendredi'
        WHEN 6 THEN 'Samedi'
        ELSE 'Dimanche'
    END,
    EXTRACT(WEEK FROM d)::SMALLINT,
    EXTRACT(MONTH FROM d)::SMALLINT,
    CASE EXTRACT(MONTH FROM d)
        WHEN 1 THEN 'Janvier'
        WHEN 2 THEN 'Fevrier'
        WHEN 3 THEN 'Mars'
        WHEN 4 THEN 'Avril'
        WHEN 5 THEN 'Mai'
        WHEN 6 THEN 'Juin'
        WHEN 7 THEN 'Juillet'
        WHEN 8 THEN 'Aout'
        WHEN 9 THEN 'Septembre'
        WHEN 10 THEN 'Octobre'
        WHEN 11 THEN 'Novembre'
        ELSE 'Decembre'
    END,
    EXTRACT(QUARTER FROM d)::SMALLINT,
    'T' || EXTRACT(QUARTER FROM d)::TEXT || ' ' || EXTRACT(YEAR FROM d)::TEXT,
    CASE WHEN EXTRACT(MONTH FROM d) <= 6 THEN 1 ELSE 2 END,
    EXTRACT(YEAR FROM d)::SMALLINT,
    EXTRACT(ISODOW FROM d) IN (6, 7),
    FALSE,
    NULL,
    EXTRACT(DAY FROM (DATE_TRUNC('MONTH', d) + INTERVAL '1 MONTH - 1 day'))::SMALLINT,
    EXTRACT(DAY FROM d) = 1,
    d::date = (DATE_TRUNC('MONTH', d) + INTERVAL '1 MONTH - 1 day')::date
FROM generate_series('2026-01-01'::date, '2026-04-30'::date, '1 day') AS g(d);

INSERT INTO sid_fraude.dim_client (
    id_client,
    nom,
    prenom,
    date_naissance,
    age,
    email,
    telephone,
    ville_residence,
    solde_moyen_mensuel,
    profil_risque_base,
    date_creation_compte,
    statut_compte,
    en_blacklist,
    date_blacklist,
    source_fichier
)
VALUES
    ('C001', 'Rakoto', 'Aina', '1991-04-12', 35, 'aina.rakoto@example.com', '+261340000001', 'Antananarivo', 850000.00, 'MOYEN', '2020-02-10', 'ACTIF', FALSE, NULL, 'seed_demo'),
    ('C002', 'Razanamasy', 'Tiana', '1987-08-21', 38, 'tiana.razanamasy@example.com', '+261340000002', 'Toamasina', 1250000.00, 'ELEVE', '2019-07-22', 'ACTIF', FALSE, NULL, 'seed_demo'),
    ('C003', 'Andriamiarisoa', 'Lova', '1995-01-07', 31, 'lova.andriamiarisoa@example.com', '+261340000003', 'Mahajanga', 640000.00, 'ELEVE', '2021-11-03', 'ACTIF', TRUE, '2026-01-20', 'seed_demo'),
    ('C004', 'Rabary', 'Miora', '1990-06-18', 35, 'miora.rabary@example.com', '+261340000004', 'Fianarantsoa', 940000.00, 'MOYEN', '2018-04-14', 'ACTIF', FALSE, NULL, 'seed_demo'),
    ('C005', 'Raveloson', 'Hery', '1984-12-02', 41, 'hery.raveloson@example.com', '+261340000005', 'Antsirabe', 1570000.00, 'FAIBLE', '2017-09-29', 'ACTIF', FALSE, NULL, 'seed_demo');

INSERT INTO sid_fraude.dim_marchand (
    id_marchand,
    nom_marchand,
    ville_marchand,
    categorie,
    en_blacklist,
    date_blacklist,
    source_signalement,
    motif_blacklist,
    source_fichier
)
VALUES
    ('M001', 'CanalPay Market', 'Antananarivo', 'Marketplace', FALSE, NULL, NULL, NULL, 'seed_demo'),
    ('M002', 'Oceanic Travels', 'Toamasina', 'Voyage', FALSE, NULL, NULL, NULL, 'seed_demo'),
    ('M003', 'SilverTech Online', 'Antananarivo', 'Electronique', FALSE, NULL, NULL, NULL, 'seed_demo'),
    ('M004', 'RapidCash Hub', 'Antananarivo', 'Transfert', TRUE, '2026-02-01', 'Cellule fraude', 'Marchand recense dans plusieurs signalements', 'seed_demo');

WITH seed_transactions AS (
    SELECT * FROM (
        VALUES
            ('TXN-1001', 'C001', 'M001', DATE '2026-01-08', 120000.00, 'Antananarivo', 'MOBILE', 10, FALSE, FALSE, FALSE, FALSE, FALSE, 'R1:0 R2:0 R3:0 R4:0 R5:0', FALSE, 0, 280000.00),
            ('TXN-1002', 'C002', 'M002', DATE '2026-01-15', 980000.00, 'Toamasina', 'POS', 14, TRUE, FALSE, FALSE, FALSE, FALSE, 'R1:40 R2:0 R3:0 R4:0 R5:0', FALSE, 1, 410000.00),
            ('TXN-1003', 'C003', 'M003', DATE '2026-01-28', 4500000.00, 'Antananarivo', 'WEB', 2, FALSE, TRUE, TRUE, FALSE, FALSE, 'R1:0 R2:50 R3:30 R4:0 R5:0', TRUE, 2, 520000.00),
            ('TXN-1004', 'C001', 'M001', DATE '2026-02-03', 350000.00, 'Antsirabe', 'ATM', 23, FALSE, FALSE, FALSE, FALSE, TRUE, 'R1:0 R2:0 R3:0 R4:0 R5:10', FALSE, 1, 280000.00),
            ('TXN-1005', 'C004', 'M004', DATE '2026-02-19', 6700000.00, 'Antananarivo', 'WEB', 1, TRUE, FALSE, TRUE, FALSE, TRUE, 'R1:40 R2:0 R3:30 R4:0 R5:10', TRUE, 3, 610000.00),
            ('TXN-1006', 'C005', 'M002', DATE '2026-02-27', 210000.00, 'Mahajanga', 'POS', 11, FALSE, FALSE, FALSE, TRUE, FALSE, 'R1:0 R2:0 R3:0 R4:20 R5:0', FALSE, 1, 460000.00),
            ('TXN-1007', 'C002', 'M003', DATE '2026-03-05', 5300000.00, 'Fianarantsoa', 'WEB', 3, TRUE, TRUE, FALSE, FALSE, FALSE, 'R1:40 R2:50 R3:0 R4:0 R5:0', TRUE, 2, 410000.00),
            ('TXN-1008', 'C003', 'M001', DATE '2026-03-17', 150000.00, 'Antananarivo', 'MOBILE', 13, FALSE, FALSE, FALSE, FALSE, FALSE, 'R1:0 R2:0 R3:0 R4:0 R5:0', FALSE, 0, 520000.00),
            ('TXN-1009', 'C004', 'M004', DATE '2026-03-26', 3200000.00, 'Antananarivo', 'WEB', 4, FALSE, TRUE, TRUE, FALSE, FALSE, 'R1:0 R2:50 R3:30 R4:0 R5:0', TRUE, 2, 610000.00),
            ('TXN-1010', 'C001', 'M002', DATE '2026-04-02', 780000.00, 'Toamasina', 'POS', 16, TRUE, FALSE, TRUE, FALSE, FALSE, 'R1:40 R2:0 R3:30 R4:0 R5:0', FALSE, 2, 280000.00),
            ('TXN-1011', 'C005', 'M004', DATE '2026-04-15', 8900000.00, 'Antananarivo', 'WEB', 1, TRUE, TRUE, TRUE, TRUE, TRUE, 'R1:40 R2:50 R3:30 R4:20 R5:10', TRUE, 5, 460000.00),
            ('TXN-1012', 'C002', 'M001', DATE '2026-04-22', 420000.00, 'Antananarivo', 'MOBILE', 9, FALSE, FALSE, FALSE, FALSE, FALSE, 'R1:0 R2:0 R3:0 R4:0 R5:0', FALSE, 0, 410000.00)
    ) AS t(
        id_transaction,
        id_client,
        id_marchand,
        date_transaction,
        montant,
        ville_achat,
        canal,
        heure_transaction,
        flag_geo_anomalie,
        flag_blacklist,
        flag_montant_anormal,
        flag_frequence_elevee,
        flag_horaire_suspect,
        score_detail,
        flag_fraude,
        nb_flags_actifs,
        montant_moyen_client
    )
)
INSERT INTO sid_fraude.fait_transactions (
    id_transaction,
    id_client,
    id_temps,
    id_marchand,
    id_statut,
    montant,
    devise,
    montant_eur,
    ville_achat,
    canal,
    heure_transaction,
    jour_semaine_num,
    flag_geo_anomalie,
    flag_blacklist,
    flag_montant_anormal,
    flag_frequence_elevee,
    flag_horaire_suspect,
    score_risque,
    score_detail,
    flag_fraude,
    nb_flags_actifs,
    montant_moyen_client,
    ratio_montant,
    date_chargement,
    date_maj,
    source_fichier,
    version_etl
)
SELECT
    id_transaction,
    id_client,
    TO_CHAR(date_transaction, 'YYYYMMDD')::INTEGER,
    id_marchand,
    sid_fraude.get_statut_from_score(
        sid_fraude.calcul_score_risque(
            flag_geo_anomalie,
            flag_blacklist,
            flag_montant_anormal,
            flag_frequence_elevee,
            flag_horaire_suspect
        )
    ),
    montant,
    'MGA',
    ROUND((montant / 4900.0)::NUMERIC, 4),
    ville_achat,
    canal,
    heure_transaction,
    EXTRACT(ISODOW FROM date_transaction)::SMALLINT,
    flag_geo_anomalie,
    flag_blacklist,
    flag_montant_anormal,
    flag_frequence_elevee,
    flag_horaire_suspect,
    sid_fraude.calcul_score_risque(
        flag_geo_anomalie,
        flag_blacklist,
        flag_montant_anormal,
        flag_frequence_elevee,
        flag_horaire_suspect
    ),
    score_detail,
    flag_fraude,
    nb_flags_actifs,
    montant_moyen_client,
    ROUND((montant / NULLIF(montant_moyen_client, 0))::NUMERIC, 4),
    NOW(),
    NOW(),
    'seed_demo',
    '1.0'
FROM seed_transactions;

UPDATE sid_fraude.dim_client AS dc
SET
    nb_transactions_total = agg.nb_transactions,
    nb_fraudes_total = agg.nb_fraudes,
    montant_fraude_total = agg.montant_fraude_total,
    date_maj = NOW()
FROM (
    SELECT
        id_client,
        COUNT(*) AS nb_transactions,
        SUM(CASE WHEN flag_fraude THEN 1 ELSE 0 END) AS nb_fraudes,
        SUM(CASE WHEN flag_fraude THEN montant ELSE 0 END) AS montant_fraude_total
    FROM sid_fraude.fait_transactions
    GROUP BY id_client
) AS agg
WHERE dc.id_client = agg.id_client;
