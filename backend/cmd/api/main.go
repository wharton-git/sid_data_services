package main

import (
	"log"

	"github.com/gin-gonic/gin"

	"sid/backend/internal/config"
	"sid/backend/internal/database"
	"sid/backend/internal/handlers"
	"sid/backend/internal/repositories"
	"sid/backend/internal/services"
)

func main() {
	cfg := config.Load()

	db, err := database.Open(cfg)
	if err != nil {
		log.Fatalf("database connection failed: %v", err)
	}
	defer db.Close()

	repo := repositories.NewWarehouseRepository(db)
	service := services.NewWarehouseService(repo)
	handler := handlers.NewWarehouseHandler(service)

	router := gin.Default()
	router.Use(handlers.CORSMiddleware())

	api := router.Group("/api")
	{
		api.GET("/health", handler.Health)
		api.GET("/dashboard/summary", handler.GetDashboardSummary)
		api.GET("/alerts/urgent", handler.GetUrgentAlerts)
		api.GET("/kpis/monthly", handler.GetMonthlyKPIs)
		api.GET("/transactions", handler.GetTransactions)
		api.GET("/clients/risky", handler.GetRiskyClients)
		api.GET("/merchants/suspicious", handler.GetSuspiciousMerchants)
		api.POST("/import/transactions", handler.ImportTransactions)
		api.POST("/demo/generate-transactions", handler.GenerateDemoTransactions)
	}

	log.Printf("SID backend listening on :%s", cfg.Port)
	if err := router.Run(":" + cfg.Port); err != nil {
		log.Fatalf("server failed: %v", err)
	}
}
