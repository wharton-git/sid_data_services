package repositories

import (
	"context"
	"database/sql"

	"sid/backend/internal/models"
)

type WarehouseRepository struct {
	db *sql.DB
}

func NewWarehouseRepository(db *sql.DB) *WarehouseRepository {
	return &WarehouseRepository{db: db}
}

func (r *WarehouseRepository) GetDashboardSummary(ctx context.Context) (models.DashboardSummary, error) {
	const query = `
		SELECT
			COUNT(*)::BIGINT,
			COALESCE(SUM(CASE WHEN flag_fraude THEN 1 ELSE 0 END), 0)::BIGINT,
			COALESCE(SUM(CASE WHEN flag_fraude THEN montant ELSE 0 END), 0)::DOUBLE PRECISION,
			COALESCE(ROUND(AVG(score_risque)::NUMERIC, 1), 0)::DOUBLE PRECISION,
			(SELECT COUNT(*)::BIGINT FROM sid_fraude.v_alertes_urgentes)
		FROM sid_fraude.v_transactions_enrichies;
	`

	var summary models.DashboardSummary
	err := r.db.QueryRowContext(ctx, query).Scan(
		&summary.TotalTransactions,
		&summary.FraudCount,
		&summary.TotalFraudAmount,
		&summary.AverageRiskScore,
		&summary.UrgentAlertCount,
	)

	return summary, err
}

func (r *WarehouseRepository) ListUrgentAlerts(ctx context.Context, limit int) ([]models.UrgentAlert, error) {
	const query = `
		SELECT
			id_transaction,
			client_nom_complet,
			nom_marchand,
			categorie,
			montant::DOUBLE PRECISION,
			ville_achat,
			canal,
			heure_transaction,
			score_risque,
			score_detail,
			nb_flags_actifs,
			statut_libelle,
			action_recommandee,
			date_transaction
		FROM sid_fraude.v_alertes_urgentes
		ORDER BY date_transaction DESC, score_risque DESC, montant DESC
		LIMIT $1;
	`

	rows, err := r.db.QueryContext(ctx, query, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	alerts := make([]models.UrgentAlert, 0)
	for rows.Next() {
		var alert models.UrgentAlert
		if err := rows.Scan(
			&alert.TransactionID,
			&alert.ClientName,
			&alert.MerchantName,
			&alert.Category,
			&alert.Amount,
			&alert.City,
			&alert.Channel,
			&alert.Hour,
			&alert.RiskScore,
			&alert.ScoreDetail,
			&alert.ActiveFlags,
			&alert.StatusLabel,
			&alert.RecommendedAction,
			&alert.TransactionDate,
		); err != nil {
			return nil, err
		}

		alerts = append(alerts, alert)
	}

	return alerts, rows.Err()
}

func (r *WarehouseRepository) ListMonthlyKPIs(ctx context.Context) ([]models.MonthlyKPI, error) {
	const query = `
		SELECT
			annee,
			mois,
			nom_mois,
			nom_trimestre,
			total_transactions::BIGINT,
			nb_fraudes::BIGINT,
			COALESCE(montant_fraude_mga, 0)::DOUBLE PRECISION,
			COALESCE(taux_fraude_pct, 0)::DOUBLE PRECISION,
			COALESCE(score_risque_moyen, 0)::DOUBLE PRECISION
		FROM sid_fraude.v_kpi_mensuel
		ORDER BY annee, mois;
	`

	rows, err := r.db.QueryContext(ctx, query)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	kpis := make([]models.MonthlyKPI, 0)
	for rows.Next() {
		var item models.MonthlyKPI
		if err := rows.Scan(
			&item.Year,
			&item.Month,
			&item.MonthName,
			&item.QuarterLabel,
			&item.TotalTransactions,
			&item.FraudCount,
			&item.FraudAmount,
			&item.FraudRate,
			&item.AverageRiskScore,
		); err != nil {
			return nil, err
		}

		kpis = append(kpis, item)
	}

	return kpis, rows.Err()
}

func (r *WarehouseRepository) ListTransactions(ctx context.Context, limit int) ([]models.Transaction, error) {
	const query = `
		SELECT
			id_transaction,
			id_client,
			client_nom_complet,
			id_marchand,
			nom_marchand,
			categorie,
			date_transaction,
			montant::DOUBLE PRECISION,
			ville_achat,
			canal,
			score_risque,
			flag_fraude,
			statut_libelle,
			profil_risque_base
		FROM sid_fraude.v_transactions_enrichies
		ORDER BY date_transaction DESC, score_risque DESC, montant DESC
		LIMIT $1;
	`

	rows, err := r.db.QueryContext(ctx, query, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	items := make([]models.Transaction, 0)
	for rows.Next() {
		var item models.Transaction
		if err := rows.Scan(
			&item.TransactionID,
			&item.ClientID,
			&item.ClientName,
			&item.MerchantID,
			&item.MerchantName,
			&item.Category,
			&item.TransactionDate,
			&item.Amount,
			&item.City,
			&item.Channel,
			&item.RiskScore,
			&item.FraudFlag,
			&item.StatusLabel,
			&item.RiskProfile,
		); err != nil {
			return nil, err
		}

		items = append(items, item)
	}

	return items, rows.Err()
}

func (r *WarehouseRepository) ListRiskyClients(ctx context.Context, limit int) ([]models.RiskyClient, error) {
	const query = `
		SELECT
			id_client,
			nom_complet,
			ville_residence,
			profil_risque_base,
			en_blacklist,
			nb_transactions::BIGINT,
			nb_fraudes::BIGINT,
			COALESCE(taux_fraude_client_pct, 0)::DOUBLE PRECISION,
			COALESCE(score_moyen, 0)::DOUBLE PRECISION,
			score_max,
			COALESCE(montant_total_mga, 0)::DOUBLE PRECISION
		FROM sid_fraude.v_top_clients_risque
		LIMIT $1;
	`

	rows, err := r.db.QueryContext(ctx, query, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	items := make([]models.RiskyClient, 0)
	for rows.Next() {
		var item models.RiskyClient
		if err := rows.Scan(
			&item.ClientID,
			&item.ClientName,
			&item.City,
			&item.RiskProfile,
			&item.Blacklisted,
			&item.TransactionCount,
			&item.FraudCount,
			&item.FraudRate,
			&item.AverageScore,
			&item.MaxScore,
			&item.TotalAmount,
		); err != nil {
			return nil, err
		}

		items = append(items, item)
	}

	return items, rows.Err()
}

func (r *WarehouseRepository) ListSuspiciousMerchants(ctx context.Context, limit int) ([]models.SuspiciousMerchant, error) {
	const query = `
		SELECT
			id_marchand,
			nom_marchand,
			categorie,
			ville_marchand,
			en_blacklist,
			nb_transactions::BIGINT,
			nb_fraudes::BIGINT,
			COALESCE(score_moyen, 0)::DOUBLE PRECISION,
			COALESCE(montant_total_mga, 0)::DOUBLE PRECISION
		FROM sid_fraude.v_top_marchands_suspects
		WHERE nb_fraudes > 0
		LIMIT $1;
	`

	rows, err := r.db.QueryContext(ctx, query, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	items := make([]models.SuspiciousMerchant, 0)
	for rows.Next() {
		var item models.SuspiciousMerchant
		if err := rows.Scan(
			&item.MerchantID,
			&item.MerchantName,
			&item.Category,
			&item.City,
			&item.Blacklisted,
			&item.TransactionCount,
			&item.FraudCount,
			&item.AverageScore,
			&item.TotalAmount,
		); err != nil {
			return nil, err
		}

		items = append(items, item)
	}

	return items, rows.Err()
}
