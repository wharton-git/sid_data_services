package models

import "time"

type StagingTransaction struct {
	TransactionID    string
	ClientID         string
	MerchantID       string
	MerchantName     string
	MerchantCategory string
	Amount           float64
	City             string
	ResidenceCity    string
	Channel          string
	Currency         string
	TransactionDate  time.Time
}

type ClientSeed struct {
	ClientID       string
	ResidenceCity  string
	AverageBalance float64
	RiskProfile    string
	Blacklisted    bool
}

type MerchantSeed struct {
	MerchantID   string
	MerchantName string
	Category     string
	City         string
	Blacklisted  bool
}

type ProcessingResult struct {
	RowsProcessed int `json:"rows_processed"`
	NewAlerts     int `json:"new_alerts"`
}

type PipelineResponse struct {
	Message       string `json:"message"`
	RowsImported  int    `json:"rows_imported,omitempty"`
	RowsGenerated int    `json:"rows_generated,omitempty"`
	RowsProcessed int    `json:"rows_processed"`
	NewAlerts     int    `json:"new_alerts"`
}

type GenerateTransactionsRequest struct {
	Count int `json:"count"`
}
