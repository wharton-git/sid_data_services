SET search_path TO sid_fraude, public;

CREATE OR REPLACE FUNCTION sid_fraude.parse_timestamp_flexible(p_date VARCHAR)
RETURNS TIMESTAMP AS $$
BEGIN
    BEGIN RETURN p_date::TIMESTAMP; EXCEPTION WHEN OTHERS THEN NULL; END;
    BEGIN RETURN TO_TIMESTAMP(p_date, 'YYYY-MM-DD HH24:MI:SS'); EXCEPTION WHEN OTHERS THEN NULL; END;
    BEGIN RETURN TO_TIMESTAMP(p_date, 'DD/MM/YYYY HH24:MI:SS'); EXCEPTION WHEN OTHERS THEN NULL; END;
    BEGIN RETURN TO_TIMESTAMP(p_date, 'DD-MM-YYYY HH24:MI:SS'); EXCEPTION WHEN OTHERS THEN NULL; END;
    BEGIN RETURN TO_TIMESTAMP(p_date, 'YYYY-MM-DD"T"HH24:MI:SS'); EXCEPTION WHEN OTHERS THEN NULL; END;
    BEGIN RETURN sid_fraude.parse_date_flexible(p_date)::TIMESTAMP; EXCEPTION WHEN OTHERS THEN NULL; END;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql IMMUTABLE;

CREATE OR REPLACE FUNCTION sid_fraude.parse_numeric_flexible(p_value VARCHAR)
RETURNS NUMERIC AS $$
BEGIN
    BEGIN RETURN REPLACE(TRIM(p_value), ',', '.')::NUMERIC; EXCEPTION WHEN OTHERS THEN NULL; END;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql IMMUTABLE;

CREATE OR REPLACE FUNCTION sid_fraude.process_pending_stg_transactions()
RETURNS TABLE(rows_processed INTEGER, new_alerts INTEGER) AS $$
DECLARE
    v_log_id         INTEGER;
    v_rows_lues      INTEGER := 0;
    v_rows_rejetees  INTEGER := 0;
    v_rows_ok        INTEGER := 0;
    v_new_alerts     INTEGER := 0;
BEGIN
    INSERT INTO sid_fraude.log_etl (job_nom, job_etape, statut, message)
    VALUES ('process_pending_stg_transactions', 'START', 'EN_COURS', 'Traitement des transactions staging')
    RETURNING log_id INTO v_log_id;

    SELECT COUNT(*)
    INTO v_rows_lues
    FROM sid_fraude.stg_transactions
    WHERE stg_statut_traitement = 'EN_ATTENTE';

    UPDATE sid_fraude.stg_transactions st
    SET
        stg_statut_traitement = 'REJETE',
        stg_message_erreur = TRIM(BOTH ';' FROM CONCAT(
            CASE WHEN NULLIF(TRIM(st.id_transaction), '') IS NULL THEN 'id_transaction manquant; ' ELSE '' END,
            CASE WHEN NULLIF(TRIM(st.id_client), '') IS NULL THEN 'id_client manquant; ' ELSE '' END,
            CASE WHEN NULLIF(TRIM(st.id_marchand), '') IS NULL THEN 'id_marchand manquant; ' ELSE '' END,
            CASE WHEN sid_fraude.parse_numeric_flexible(st.montant) IS NULL THEN 'montant invalide; ' ELSE '' END,
            CASE WHEN sid_fraude.parse_numeric_flexible(st.montant) <= 0 THEN 'montant doit etre positif; ' ELSE '' END,
            CASE WHEN sid_fraude.parse_timestamp_flexible(st.date_transaction) IS NULL THEN 'date_transaction invalide; ' ELSE '' END
        ))
    WHERE stg_statut_traitement = 'EN_ATTENTE'
      AND (
          NULLIF(TRIM(st.id_transaction), '') IS NULL OR
          NULLIF(TRIM(st.id_client), '') IS NULL OR
          NULLIF(TRIM(st.id_marchand), '') IS NULL OR
          sid_fraude.parse_numeric_flexible(st.montant) IS NULL OR
          sid_fraude.parse_numeric_flexible(st.montant) <= 0 OR
          sid_fraude.parse_timestamp_flexible(st.date_transaction) IS NULL
      );

    GET DIAGNOSTICS v_rows_rejetees = ROW_COUNT;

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
    SELECT DISTINCT
        TO_CHAR(p.txn_ts::DATE, 'YYYYMMDD')::INTEGER,
        p.txn_ts::DATE,
        EXTRACT(DAY FROM p.txn_ts)::SMALLINT,
        CASE EXTRACT(ISODOW FROM p.txn_ts)
            WHEN 1 THEN 'Lundi'
            WHEN 2 THEN 'Mardi'
            WHEN 3 THEN 'Mercredi'
            WHEN 4 THEN 'Jeudi'
            WHEN 5 THEN 'Vendredi'
            WHEN 6 THEN 'Samedi'
            ELSE 'Dimanche'
        END,
        EXTRACT(WEEK FROM p.txn_ts)::SMALLINT,
        EXTRACT(MONTH FROM p.txn_ts)::SMALLINT,
        CASE EXTRACT(MONTH FROM p.txn_ts)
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
        EXTRACT(QUARTER FROM p.txn_ts)::SMALLINT,
        'T' || EXTRACT(QUARTER FROM p.txn_ts)::TEXT || ' ' || EXTRACT(YEAR FROM p.txn_ts)::TEXT,
        CASE WHEN EXTRACT(MONTH FROM p.txn_ts) <= 6 THEN 1 ELSE 2 END,
        EXTRACT(YEAR FROM p.txn_ts)::SMALLINT,
        EXTRACT(ISODOW FROM p.txn_ts) IN (6, 7),
        FALSE,
        NULL,
        EXTRACT(DAY FROM (DATE_TRUNC('MONTH', p.txn_ts) + INTERVAL '1 MONTH - 1 day'))::SMALLINT,
        EXTRACT(DAY FROM p.txn_ts) = 1,
        p.txn_ts::DATE = (DATE_TRUNC('MONTH', p.txn_ts) + INTERVAL '1 MONTH - 1 day')::DATE
    FROM (
        SELECT sid_fraude.parse_timestamp_flexible(date_transaction) AS txn_ts
        FROM sid_fraude.stg_transactions
        WHERE stg_statut_traitement = 'EN_ATTENTE'
    ) p
    WHERE p.txn_ts IS NOT NULL
    ON CONFLICT (id_temps) DO NOTHING;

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
    SELECT DISTINCT
        TRIM(st.id_client),
        'Client',
        TRIM(st.id_client),
        (CURRENT_DATE - INTERVAL '30 years')::DATE,
        30,
        NULL::VARCHAR(200),
        NULL::VARCHAR(40),
        COALESCE(NULLIF(TRIM(st.ville_residence), ''), NULLIF(TRIM(st.ville_achat), ''), 'Antananarivo'),
        GREATEST(COALESCE(sid_fraude.parse_numeric_flexible(st.montant), 250000) * 1.50, 400000),
        CASE
            WHEN COALESCE(sid_fraude.parse_numeric_flexible(st.montant), 0) >= 2000000 THEN 'ELEVE'
            WHEN COALESCE(sid_fraude.parse_numeric_flexible(st.montant), 0) >= 800000 THEN 'MOYEN'
            ELSE 'FAIBLE'
        END,
        (CURRENT_DATE - INTERVAL '30 days')::DATE,
        'ACTIF',
        FALSE,
        NULL::DATE,
        COALESCE(NULLIF(TRIM(st.stg_source_fichier), ''), 'dynamic_pipeline')
    FROM sid_fraude.stg_transactions st
    WHERE st.stg_statut_traitement = 'EN_ATTENTE'
      AND NOT EXISTS (
          SELECT 1
          FROM sid_fraude.dim_client dc
          WHERE dc.id_client = TRIM(st.id_client)
      )
    ON CONFLICT (id_client) DO NOTHING;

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
    SELECT DISTINCT
        TRIM(st.id_marchand),
        COALESCE(NULLIF(TRIM(st.nom_marchand), ''), 'Marchand ' || TRIM(st.id_marchand)),
        COALESCE(NULLIF(TRIM(st.ville_achat), ''), 'Antananarivo'),
        COALESCE(NULLIF(TRIM(st.categorie_marchand), ''), 'Divers'),
        FALSE,
        NULL::DATE,
        NULL::VARCHAR(80),
        NULL::TEXT,
        COALESCE(NULLIF(TRIM(st.stg_source_fichier), ''), 'dynamic_pipeline')
    FROM sid_fraude.stg_transactions st
    WHERE st.stg_statut_traitement = 'EN_ATTENTE'
      AND NOT EXISTS (
          SELECT 1
          FROM sid_fraude.dim_marchand dm
          WHERE dm.id_marchand = TRIM(st.id_marchand)
            AND dm.est_courant = TRUE
      );

    WITH pending AS (
        SELECT
            st.stg_id,
            TRIM(st.id_transaction) AS id_transaction,
            TRIM(st.id_client) AS id_client,
            TRIM(st.id_marchand) AS id_marchand,
            COALESCE(NULLIF(TRIM(st.nom_marchand), ''), 'Marchand ' || TRIM(st.id_marchand)) AS nom_marchand,
            COALESCE(NULLIF(TRIM(st.categorie_marchand), ''), 'Divers') AS categorie_marchand,
            sid_fraude.parse_timestamp_flexible(st.date_transaction) AS txn_ts,
            sid_fraude.parse_numeric_flexible(st.montant) AS montant_num,
            COALESCE(NULLIF(TRIM(st.devise), ''), 'MGA') AS devise,
            COALESCE(NULLIF(TRIM(st.ville_achat), ''), 'Antananarivo') AS ville_achat,
            COALESCE(NULLIF(TRIM(st.ville_residence), ''), NULLIF(TRIM(st.ville_achat), ''), 'Antananarivo') AS ville_residence,
            COALESCE(NULLIF(TRIM(st.canal), ''), 'WEB') AS canal,
            COALESCE(NULLIF(TRIM(st.stg_source_fichier), ''), 'dynamic_pipeline') AS source_fichier
        FROM sid_fraude.stg_transactions st
        WHERE st.stg_statut_traitement = 'EN_ATTENTE'
    ),
    prepared AS (
        SELECT
            p.*,
            dc.ville_residence AS client_ville_residence,
            COALESCE(dc.en_blacklist, FALSE) AS client_blacklist,
            COALESCE(dm.en_blacklist, FALSE) AS merchant_blacklist,
            COALESCE(
                NULLIF(dc.solde_moyen_mensuel, 0),
                (SELECT AVG(ft.montant) FROM sid_fraude.fait_transactions ft WHERE ft.id_client = p.id_client),
                GREATEST(p.montant_num * 1.30, 250000)
            ) AS reference_amount,
            COUNT(*) OVER (PARTITION BY p.id_client, p.txn_ts::DATE) AS pending_same_day_count,
            EXTRACT(HOUR FROM p.txn_ts)::SMALLINT AS txn_hour,
            EXTRACT(ISODOW FROM p.txn_ts)::SMALLINT AS txn_dow
        FROM pending p
        JOIN sid_fraude.dim_client dc
          ON dc.id_client = p.id_client
        JOIN sid_fraude.dim_marchand dm
          ON dm.id_marchand = p.id_marchand
         AND dm.est_courant = TRUE
    ),
    scored AS (
        SELECT
            p.*,
            (p.ville_achat <> COALESCE(p.client_ville_residence, p.ville_residence, p.ville_achat)) AS flag_geo,
            (p.client_blacklist OR p.merchant_blacklist) AS flag_blacklist,
            (p.montant_num >= GREATEST(p.reference_amount * 1.80, 1500000)) AS flag_montant,
            (
                (
                    SELECT COUNT(*)
                    FROM sid_fraude.fait_transactions ft
                    WHERE ft.id_client = p.id_client
                      AND ft.id_temps = TO_CHAR(p.txn_ts::DATE, 'YYYYMMDD')::INTEGER
                ) + p.pending_same_day_count
            ) >= 3 AS flag_freq,
            (p.txn_hour < 5 OR p.txn_hour >= 23) AS flag_horaire
        FROM prepared p
    ),
    finalized AS (
        SELECT
            s.*,
            sid_fraude.calcul_score_risque(
                s.flag_geo,
                s.flag_blacklist,
                s.flag_montant,
                s.flag_freq,
                s.flag_horaire
            ) AS score_risque
        FROM scored s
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
        f.id_transaction,
        f.id_client,
        TO_CHAR(f.txn_ts::DATE, 'YYYYMMDD')::INTEGER,
        f.id_marchand,
        sid_fraude.get_statut_from_score(f.score_risque),
        f.montant_num,
        f.devise,
        ROUND((f.montant_num / 4900.0)::NUMERIC, 4),
        f.ville_achat,
        f.canal,
        f.txn_hour,
        f.txn_dow,
        f.flag_geo,
        f.flag_blacklist,
        f.flag_montant,
        f.flag_freq,
        f.flag_horaire,
        f.score_risque,
        CONCAT(
            'R1:', CASE WHEN f.flag_geo THEN 40 ELSE 0 END,
            ' R2:', CASE WHEN f.flag_blacklist THEN 50 ELSE 0 END,
            ' R3:', CASE WHEN f.flag_montant THEN 30 ELSE 0 END,
            ' R4:', CASE WHEN f.flag_freq THEN 20 ELSE 0 END,
            ' R5:', CASE WHEN f.flag_horaire THEN 10 ELSE 0 END
        ),
        f.score_risque >= 80,
        (CASE WHEN f.flag_geo THEN 1 ELSE 0 END
         + CASE WHEN f.flag_blacklist THEN 1 ELSE 0 END
         + CASE WHEN f.flag_montant THEN 1 ELSE 0 END
         + CASE WHEN f.flag_freq THEN 1 ELSE 0 END
         + CASE WHEN f.flag_horaire THEN 1 ELSE 0 END)::SMALLINT,
        f.reference_amount,
        ROUND((f.montant_num / NULLIF(f.reference_amount, 0))::NUMERIC, 4),
        NOW(),
        NOW(),
        f.source_fichier,
        'dynamic-1.0'
    FROM finalized f
    ON CONFLICT (id_transaction) DO UPDATE SET
        id_client = EXCLUDED.id_client,
        id_temps = EXCLUDED.id_temps,
        id_marchand = EXCLUDED.id_marchand,
        id_statut = EXCLUDED.id_statut,
        montant = EXCLUDED.montant,
        devise = EXCLUDED.devise,
        montant_eur = EXCLUDED.montant_eur,
        ville_achat = EXCLUDED.ville_achat,
        canal = EXCLUDED.canal,
        heure_transaction = EXCLUDED.heure_transaction,
        jour_semaine_num = EXCLUDED.jour_semaine_num,
        flag_geo_anomalie = EXCLUDED.flag_geo_anomalie,
        flag_blacklist = EXCLUDED.flag_blacklist,
        flag_montant_anormal = EXCLUDED.flag_montant_anormal,
        flag_frequence_elevee = EXCLUDED.flag_frequence_elevee,
        flag_horaire_suspect = EXCLUDED.flag_horaire_suspect,
        score_risque = EXCLUDED.score_risque,
        score_detail = EXCLUDED.score_detail,
        flag_fraude = EXCLUDED.flag_fraude,
        nb_flags_actifs = EXCLUDED.nb_flags_actifs,
        montant_moyen_client = EXCLUDED.montant_moyen_client,
        ratio_montant = EXCLUDED.ratio_montant,
        date_maj = NOW(),
        source_fichier = EXCLUDED.source_fichier,
        version_etl = EXCLUDED.version_etl;

    GET DIAGNOSTICS v_rows_ok = ROW_COUNT;

    WITH pending AS (
        SELECT
            TRIM(st.id_client) AS id_client,
            sid_fraude.parse_timestamp_flexible(st.date_transaction) AS txn_ts,
            sid_fraude.parse_numeric_flexible(st.montant) AS montant_num,
            COALESCE(NULLIF(TRIM(st.ville_achat), ''), 'Antananarivo') AS ville_achat
        FROM sid_fraude.stg_transactions st
        WHERE st.stg_statut_traitement = 'EN_ATTENTE'
    ),
    prepared AS (
        SELECT
            p.*,
            dc.ville_residence,
            COALESCE(dc.en_blacklist, FALSE) AS client_blacklist,
            COALESCE(dm.en_blacklist, FALSE) AS merchant_blacklist,
            COALESCE(
                NULLIF(dc.solde_moyen_mensuel, 0),
                (SELECT AVG(ft.montant) FROM sid_fraude.fait_transactions ft WHERE ft.id_client = p.id_client),
                GREATEST(p.montant_num * 1.30, 250000)
            ) AS reference_amount,
            COUNT(*) OVER (PARTITION BY p.id_client, p.txn_ts::DATE) AS pending_same_day_count,
            EXTRACT(HOUR FROM p.txn_ts)::SMALLINT AS txn_hour
        FROM pending p
        JOIN sid_fraude.dim_client dc
          ON dc.id_client = p.id_client
        JOIN sid_fraude.stg_transactions st
          ON TRIM(st.id_client) = p.id_client
         AND sid_fraude.parse_timestamp_flexible(st.date_transaction) = p.txn_ts
        JOIN sid_fraude.dim_marchand dm
          ON dm.id_marchand = TRIM(st.id_marchand)
         AND dm.est_courant = TRUE
        WHERE st.stg_statut_traitement = 'EN_ATTENTE'
    )
    SELECT COUNT(*)
    INTO v_new_alerts
    FROM prepared p
    WHERE sid_fraude.calcul_score_risque(
        p.ville_achat <> COALESCE(p.ville_residence, p.ville_achat),
        p.client_blacklist OR p.merchant_blacklist,
        p.montant_num >= GREATEST(p.reference_amount * 1.80, 1500000),
        (
            (
                SELECT COUNT(*)
                FROM sid_fraude.fait_transactions ft
                WHERE ft.id_client = p.id_client
                  AND ft.id_temps = TO_CHAR(p.txn_ts::DATE, 'YYYYMMDD')::INTEGER
            ) + p.pending_same_day_count
        ) >= 3,
        p.txn_hour < 5 OR p.txn_hour >= 23
    ) >= 80;

    UPDATE sid_fraude.dim_client dc
    SET
        nb_transactions_total = agg.nb_transactions,
        nb_fraudes_total = agg.nb_fraudes,
        montant_fraude_total = agg.montant_fraude_total,
        date_maj = NOW()
    FROM (
        SELECT
            ft.id_client,
            COUNT(*) AS nb_transactions,
            SUM(CASE WHEN ft.flag_fraude THEN 1 ELSE 0 END) AS nb_fraudes,
            SUM(CASE WHEN ft.flag_fraude THEN ft.montant ELSE 0 END) AS montant_fraude_total
        FROM sid_fraude.fait_transactions ft
        WHERE ft.id_client IN (
            SELECT DISTINCT TRIM(id_client)
            FROM sid_fraude.stg_transactions
            WHERE stg_statut_traitement = 'EN_ATTENTE'
        )
        GROUP BY ft.id_client
    ) agg
    WHERE dc.id_client = agg.id_client;

    UPDATE sid_fraude.stg_transactions
    SET
        stg_statut_traitement = 'TRAITE',
        stg_message_erreur = NULL
    WHERE stg_statut_traitement = 'EN_ATTENTE';

    UPDATE sid_fraude.log_etl
    SET
        job_etape = 'END',
        date_fin = NOW(),
        nb_lignes_lues = v_rows_lues,
        nb_lignes_ok = v_rows_ok,
        nb_lignes_rejetees = v_rows_rejetees,
        statut = 'TERMINE',
        message = 'Traitement staging termine'
    WHERE log_id = v_log_id;

    RETURN QUERY SELECT v_rows_ok, v_new_alerts;
EXCEPTION
    WHEN OTHERS THEN
        IF v_log_id IS NOT NULL THEN
            UPDATE sid_fraude.log_etl
            SET
                job_etape = 'FAILED',
                date_fin = NOW(),
                nb_lignes_lues = v_rows_lues,
                nb_lignes_ok = v_rows_ok,
                nb_lignes_rejetees = v_rows_rejetees,
                statut = 'ECHEC',
                message = SQLERRM
            WHERE log_id = v_log_id;
        END IF;
        RAISE;
END;
$$ LANGUAGE plpgsql;
