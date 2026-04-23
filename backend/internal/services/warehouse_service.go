package services

import (
	"context"

	"sid/backend/internal/models"
	"sid/backend/internal/repositories"
)

type WarehouseService struct {
	repo *repositories.WarehouseRepository
}

func NewWarehouseService(repo *repositories.WarehouseRepository) *WarehouseService {
	return &WarehouseService{repo: repo}
}

func (s *WarehouseService) GetDashboardSummary(ctx context.Context) (models.DashboardSummary, error) {
	return s.repo.GetDashboardSummary(ctx)
}

func (s *WarehouseService) ListUrgentAlerts(ctx context.Context, limit int) ([]models.UrgentAlert, error) {
	return s.repo.ListUrgentAlerts(ctx, normalizeLimit(limit, 20, 100))
}

func (s *WarehouseService) ListMonthlyKPIs(ctx context.Context) ([]models.MonthlyKPI, error) {
	return s.repo.ListMonthlyKPIs(ctx)
}

func (s *WarehouseService) ListTransactions(ctx context.Context, limit int) ([]models.Transaction, error) {
	return s.repo.ListTransactions(ctx, normalizeLimit(limit, 25, 100))
}

func (s *WarehouseService) ListRiskyClients(ctx context.Context, limit int) ([]models.RiskyClient, error) {
	return s.repo.ListRiskyClients(ctx, normalizeLimit(limit, 10, 50))
}

func (s *WarehouseService) ListSuspiciousMerchants(ctx context.Context, limit int) ([]models.SuspiciousMerchant, error) {
	return s.repo.ListSuspiciousMerchants(ctx, normalizeLimit(limit, 10, 50))
}

func normalizeLimit(limit, defaultValue, maxValue int) int {
	if limit <= 0 {
		return defaultValue
	}

	if limit > maxValue {
		return maxValue
	}

	return limit
}
