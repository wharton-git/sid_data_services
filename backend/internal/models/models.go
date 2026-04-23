package models

import "time"

type HealthResponse struct {
	Status string `json:"status"`
}

type DashboardSummary struct {
	TotalTransactions int64   `json:"totalTransactions"`
	FraudCount        int64   `json:"fraudCount"`
	TotalFraudAmount  float64 `json:"totalFraudAmount"`
	AverageRiskScore  float64 `json:"averageRiskScore"`
	UrgentAlertCount  int64   `json:"urgentAlertCount"`
}

type UrgentAlert struct {
	TransactionID     string    `json:"transactionId"`
	ClientName        string    `json:"clientName"`
	MerchantName      string    `json:"merchantName"`
	Category          string    `json:"category"`
	Amount            float64   `json:"amount"`
	City              string    `json:"city"`
	Channel           string    `json:"channel"`
	Hour              int16     `json:"hour"`
	RiskScore         int16     `json:"riskScore"`
	ScoreDetail       string    `json:"scoreDetail"`
	ActiveFlags       int16     `json:"activeFlags"`
	StatusLabel       string    `json:"statusLabel"`
	RecommendedAction string    `json:"recommendedAction"`
	TransactionDate   time.Time `json:"transactionDate"`
}

type MonthlyKPI struct {
	Year              int32   `json:"year"`
	Month             int16   `json:"month"`
	MonthName         string  `json:"monthName"`
	QuarterLabel      string  `json:"quarterLabel"`
	TotalTransactions int64   `json:"totalTransactions"`
	FraudCount        int64   `json:"fraudCount"`
	FraudAmount       float64 `json:"fraudAmount"`
	FraudRate         float64 `json:"fraudRate"`
	AverageRiskScore  float64 `json:"averageRiskScore"`
}

type Transaction struct {
	TransactionID   string    `json:"transactionId"`
	ClientID        string    `json:"clientId"`
	ClientName      string    `json:"clientName"`
	MerchantID      string    `json:"merchantId"`
	MerchantName    string    `json:"merchantName"`
	Category        string    `json:"category"`
	TransactionDate time.Time `json:"transactionDate"`
	Amount          float64   `json:"amount"`
	City            string    `json:"city"`
	Channel         string    `json:"channel"`
	RiskScore       int16     `json:"riskScore"`
	FraudFlag       bool      `json:"fraudFlag"`
	StatusLabel     string    `json:"statusLabel"`
	RiskProfile     string    `json:"riskProfile"`
}

type RiskyClient struct {
	ClientID         string  `json:"clientId"`
	ClientName       string  `json:"clientName"`
	City             string  `json:"city"`
	RiskProfile      string  `json:"riskProfile"`
	Blacklisted      bool    `json:"blacklisted"`
	TransactionCount int64   `json:"transactionCount"`
	FraudCount       int64   `json:"fraudCount"`
	FraudRate        float64 `json:"fraudRate"`
	AverageScore     float64 `json:"averageScore"`
	MaxScore         int16   `json:"maxScore"`
	TotalAmount      float64 `json:"totalAmount"`
}

type SuspiciousMerchant struct {
	MerchantID       string  `json:"merchantId"`
	MerchantName     string  `json:"merchantName"`
	Category         string  `json:"category"`
	City             string  `json:"city"`
	Blacklisted      bool    `json:"blacklisted"`
	TransactionCount int64   `json:"transactionCount"`
	FraudCount       int64   `json:"fraudCount"`
	AverageScore     float64 `json:"averageScore"`
	TotalAmount      float64 `json:"totalAmount"`
}
