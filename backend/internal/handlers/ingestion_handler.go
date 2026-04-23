package handlers

import (
	"errors"
	"net/http"

	"github.com/gin-gonic/gin"

	"sid/backend/internal/models"
	"sid/backend/internal/services"
)

func (h *WarehouseHandler) ImportTransactions(c *gin.Context) {
	fileHeader, err := c.FormFile("file")
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Aucun fichier CSV n'a ete fourni."})
		return
	}

	file, err := fileHeader.Open()
	if err != nil {
		serverError(c, err)
		return
	}
	defer file.Close()

	result, err := h.service.ImportTransactionsCSV(c.Request.Context(), file, fileHeader.Filename)
	if err != nil {
		handleServiceError(c, err)
		return
	}

	c.JSON(http.StatusOK, result)
}

func (h *WarehouseHandler) GenerateDemoTransactions(c *gin.Context) {
	request := models.GenerateTransactionsRequest{}
	if c.Request.ContentLength > 0 {
		if err := c.ShouldBindJSON(&request); err != nil {
			c.JSON(http.StatusBadRequest, gin.H{"error": "Body JSON invalide."})
			return
		}
	}

	result, err := h.service.GenerateDemoTransactions(c.Request.Context(), request.Count)
	if err != nil {
		handleServiceError(c, err)
		return
	}

	c.JSON(http.StatusOK, result)
}

func handleServiceError(c *gin.Context, err error) {
	var inputErr *services.InputError
	if errors.As(err, &inputErr) {
		c.JSON(http.StatusBadRequest, gin.H{"error": inputErr.Error()})
		return
	}

	serverError(c, err)
}
