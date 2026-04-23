package services

import (
	"errors"
	"strings"
	"testing"

	"sid/backend/internal/models"
)

func TestParseCSVTransactionsAcceptsRequiredColumnsAndDefaultsOptionalFields(t *testing.T) {
	csvContent := strings.NewReader(
		"transaction_id,client_id,merchant_id,amount,ville_achat,transaction_date\n" +
			"TXN-001,C001,M001,125000,Antananarivo,2026-04-23 10:30:00\n",
	)

	items, err := parseCSVTransactions(csvContent)
	if err != nil {
		t.Fatalf("parseCSVTransactions returned an error: %v", err)
	}

	if len(items) != 1 {
		t.Fatalf("expected 1 item, got %d", len(items))
	}

	item := items[0]
	if item.TransactionID != "TXN-001" {
		t.Fatalf("unexpected transaction id: %s", item.TransactionID)
	}
	if item.Channel != "WEB" {
		t.Fatalf("expected default channel WEB, got %s", item.Channel)
	}
	if item.Currency != "MGA" {
		t.Fatalf("expected default currency MGA, got %s", item.Currency)
	}
}

func TestParseCSVTransactionsSupportsAliasesAndOptionalFields(t *testing.T) {
	csvContent := strings.NewReader(
		"id_transaction,id_client,id_marchand,montant,city,date_transaction,merchant_name,merchant_category,residence_city,channel,currency\n" +
			"TXN-002,C002,M002,250000,Toamasina,2026-04-23T14:15:00,Oceanic Travels,Voyage,Fianarantsoa,ATM,USD\n",
	)

	items, err := parseCSVTransactions(csvContent)
	if err != nil {
		t.Fatalf("parseCSVTransactions returned an error: %v", err)
	}

	if len(items) != 1 {
		t.Fatalf("expected 1 item, got %d", len(items))
	}

	item := items[0]
	if item.MerchantName != "Oceanic Travels" {
		t.Fatalf("unexpected merchant name: %s", item.MerchantName)
	}
	if item.MerchantCategory != "Voyage" {
		t.Fatalf("unexpected merchant category: %s", item.MerchantCategory)
	}
	if item.ResidenceCity != "Fianarantsoa" {
		t.Fatalf("unexpected residence city: %s", item.ResidenceCity)
	}
	if item.Channel != "ATM" {
		t.Fatalf("unexpected channel: %s", item.Channel)
	}
	if item.Currency != "USD" {
		t.Fatalf("unexpected currency: %s", item.Currency)
	}
}

func TestParseCSVTransactionsRejectsMissingColumns(t *testing.T) {
	csvContent := strings.NewReader(
		"transaction_id,client_id,merchant_id,ville_achat,transaction_date\n" +
			"TXN-003,C003,M003,Antananarivo,2026-04-23\n",
	)

	_, err := parseCSVTransactions(csvContent)
	if err == nil {
		t.Fatal("expected an error for missing required columns")
	}

	var inputErr *InputError
	if !errors.As(err, &inputErr) {
		t.Fatalf("expected InputError, got %T", err)
	}

	if !strings.Contains(inputErr.Error(), "Colonnes CSV manquantes: amount") {
		t.Fatalf("unexpected error message: %s", inputErr.Error())
	}
}

func TestGenerateDemoTransactionsProducesBurstScenario(t *testing.T) {
	clients := []models.ClientSeed{
		{
			ClientID:       "C001",
			ResidenceCity:  "Antananarivo",
			AverageBalance: 400000,
			RiskProfile:    "MOYEN",
			Blacklisted:    false,
		},
		{
			ClientID:       "C002",
			ResidenceCity:  "Toamasina",
			AverageBalance: 700000,
			RiskProfile:    "ELEVE",
			Blacklisted:    true,
		},
	}
	merchants := []models.MerchantSeed{
		{
			MerchantID:   "M001",
			MerchantName: "CanalPay Market",
			Category:     "Marketplace",
			City:         "Antananarivo",
			Blacklisted:  false,
		},
		{
			MerchantID:   "M004",
			MerchantName: "RapidCash Hub",
			Category:     "Transfert",
			City:         "Antananarivo",
			Blacklisted:  true,
		},
	}

	items := generateDemoTransactions(clients, merchants, 8)

	if len(items) != 8 {
		t.Fatalf("expected 8 generated transactions, got %d", len(items))
	}

	burstTail := items[len(items)-3:]
	for _, item := range burstTail {
		if item.Channel != "MOBILE" {
			t.Fatalf("expected burst transactions on MOBILE channel, got %s", item.Channel)
		}
		if item.ClientID != burstTail[0].ClientID {
			t.Fatalf("expected burst transactions to share the same client, got %s and %s", burstTail[0].ClientID, item.ClientID)
		}
		if item.MerchantID != burstTail[0].MerchantID {
			t.Fatalf("expected burst transactions to share the same merchant, got %s and %s", burstTail[0].MerchantID, item.MerchantID)
		}
	}
}
