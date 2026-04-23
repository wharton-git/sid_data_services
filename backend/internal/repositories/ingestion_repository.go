package repositories

import (
	"context"
	"fmt"

	"sid/backend/internal/models"
)

func (r *WarehouseRepository) InsertStagingTransactions(ctx context.Context, items []models.StagingTransaction, source string) (int, error) {
	if len(items) == 0 {
		return 0, nil
	}

	tx, err := r.db.BeginTx(ctx, nil)
	if err != nil {
		return 0, err
	}
	defer tx.Rollback()

	const query = `
		INSERT INTO sid_fraude.stg_transactions (
			id_transaction,
			id_client,
			id_marchand,
			nom_marchand,
			categorie_marchand,
			date_transaction,
			montant,
			devise,
			ville_achat,
			ville_residence,
			canal,
			stg_source_fichier,
			stg_statut_traitement
		) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, 'EN_ATTENTE');
	`

	stmt, err := tx.PrepareContext(ctx, query)
	if err != nil {
		return 0, err
	}
	defer stmt.Close()

	for _, item := range items {
		_, err = stmt.ExecContext(
			ctx,
			item.TransactionID,
			item.ClientID,
			item.MerchantID,
			emptyToNil(item.MerchantName),
			emptyToNil(item.MerchantCategory),
			item.TransactionDate.UTC().Format("2006-01-02 15:04:05"),
			fmt.Sprintf("%.2f", item.Amount),
			defaultString(item.Currency, "MGA"),
			defaultString(item.City, "Antananarivo"),
			emptyToNil(item.ResidenceCity),
			defaultString(item.Channel, "WEB"),
			source,
		)
		if err != nil {
			return 0, err
		}
	}

	if err := tx.Commit(); err != nil {
		return 0, err
	}

	return len(items), nil
}

func (r *WarehouseRepository) ProcessStagingTransactions(ctx context.Context) (models.ProcessingResult, error) {
	const query = `SELECT rows_processed, new_alerts FROM sid_fraude.process_pending_stg_transactions();`

	var result models.ProcessingResult
	err := r.db.QueryRowContext(ctx, query).Scan(&result.RowsProcessed, &result.NewAlerts)
	return result, err
}

func (r *WarehouseRepository) ListClientSeeds(ctx context.Context) ([]models.ClientSeed, error) {
	const query = `
		SELECT
			id_client,
			ville_residence,
			COALESCE(solde_moyen_mensuel, 500000)::DOUBLE PRECISION,
			COALESCE(profil_risque_base, 'MOYEN'),
			COALESCE(en_blacklist, FALSE)
		FROM sid_fraude.dim_client
		ORDER BY id_client;
	`

	rows, err := r.db.QueryContext(ctx, query)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	items := make([]models.ClientSeed, 0)
	for rows.Next() {
		var item models.ClientSeed
		if err := rows.Scan(
			&item.ClientID,
			&item.ResidenceCity,
			&item.AverageBalance,
			&item.RiskProfile,
			&item.Blacklisted,
		); err != nil {
			return nil, err
		}

		items = append(items, item)
	}

	return items, rows.Err()
}

func (r *WarehouseRepository) ListMerchantSeeds(ctx context.Context) ([]models.MerchantSeed, error) {
	const query = `
		SELECT
			id_marchand,
			nom_marchand,
			COALESCE(categorie, 'Divers'),
			COALESCE(ville_marchand, 'Antananarivo'),
			COALESCE(en_blacklist, FALSE)
		FROM sid_fraude.dim_marchand
		WHERE est_courant = TRUE
		ORDER BY id_marchand;
	`

	rows, err := r.db.QueryContext(ctx, query)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	items := make([]models.MerchantSeed, 0)
	for rows.Next() {
		var item models.MerchantSeed
		if err := rows.Scan(
			&item.MerchantID,
			&item.MerchantName,
			&item.Category,
			&item.City,
			&item.Blacklisted,
		); err != nil {
			return nil, err
		}

		items = append(items, item)
	}

	return items, rows.Err()
}

func emptyToNil(value string) any {
	if value == "" {
		return nil
	}

	return value
}

func defaultString(value, fallback string) string {
	if value != "" {
		return value
	}

	return fallback
}
