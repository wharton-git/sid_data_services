package handlers

import (
	"net/http"
	"strconv"

	"github.com/gin-gonic/gin"

	"sid/backend/internal/models"
	"sid/backend/internal/services"
)

type WarehouseHandler struct {
	service *services.WarehouseService
}

func NewWarehouseHandler(service *services.WarehouseService) *WarehouseHandler {
	return &WarehouseHandler{service: service}
}

func CORSMiddleware() gin.HandlerFunc {
	return func(c *gin.Context) {
		c.Writer.Header().Set("Access-Control-Allow-Origin", "*")
		c.Writer.Header().Set("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
		c.Writer.Header().Set("Access-Control-Allow-Headers", "Content-Type, Authorization")

		if c.Request.Method == http.MethodOptions {
			c.AbortWithStatus(http.StatusNoContent)
			return
		}

		c.Next()
	}
}

func (h *WarehouseHandler) Health(c *gin.Context) {
	c.JSON(http.StatusOK, models.HealthResponse{Status: "ok"})
}

func (h *WarehouseHandler) GetDashboardSummary(c *gin.Context) {
	summary, err := h.service.GetDashboardSummary(c.Request.Context())
	if err != nil {
		serverError(c, err)
		return
	}

	c.JSON(http.StatusOK, summary)
}

func (h *WarehouseHandler) GetUrgentAlerts(c *gin.Context) {
	items, err := h.service.ListUrgentAlerts(c.Request.Context(), parseLimit(c, 20))
	if err != nil {
		serverError(c, err)
		return
	}

	c.JSON(http.StatusOK, items)
}

func (h *WarehouseHandler) GetMonthlyKPIs(c *gin.Context) {
	items, err := h.service.ListMonthlyKPIs(c.Request.Context())
	if err != nil {
		serverError(c, err)
		return
	}

	c.JSON(http.StatusOK, items)
}

func (h *WarehouseHandler) GetTransactions(c *gin.Context) {
	items, err := h.service.ListTransactions(c.Request.Context(), parseLimit(c, 25))
	if err != nil {
		serverError(c, err)
		return
	}

	c.JSON(http.StatusOK, items)
}

func (h *WarehouseHandler) GetRiskyClients(c *gin.Context) {
	items, err := h.service.ListRiskyClients(c.Request.Context(), parseLimit(c, 10))
	if err != nil {
		serverError(c, err)
		return
	}

	c.JSON(http.StatusOK, items)
}

func (h *WarehouseHandler) GetSuspiciousMerchants(c *gin.Context) {
	items, err := h.service.ListSuspiciousMerchants(c.Request.Context(), parseLimit(c, 10))
	if err != nil {
		serverError(c, err)
		return
	}

	c.JSON(http.StatusOK, items)
}

func parseLimit(c *gin.Context, fallback int) int {
	raw := c.DefaultQuery("limit", strconv.Itoa(fallback))
	value, err := strconv.Atoi(raw)
	if err != nil {
		return fallback
	}

	return value
}

func serverError(c *gin.Context, err error) {
	c.JSON(http.StatusInternalServerError, gin.H{
		"error": err.Error(),
	})
}
