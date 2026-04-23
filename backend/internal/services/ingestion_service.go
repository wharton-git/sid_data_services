package services

import (
	"context"
	"encoding/csv"
	"fmt"
	"io"
	"math"
	"math/rand"
	"strconv"
	"strings"
	"time"

	"sid/backend/internal/models"
)

type InputError struct {
	Message string
}

func (e *InputError) Error() string {
	return e.Message
}

func (s *WarehouseService) ImportTransactionsCSV(ctx context.Context, reader io.Reader, source string) (models.PipelineResponse, error) {
	items, err := parseCSVTransactions(reader)
	if err != nil {
		return models.PipelineResponse{}, err
	}

	inserted, err := s.InsertStagingTransactions(ctx, items, source)
	if err != nil {
		return models.PipelineResponse{}, err
	}

	result, err := s.ProcessStagingTransactions(ctx)
	if err != nil {
		return models.PipelineResponse{}, err
	}

	return models.PipelineResponse{
		Message:       "Import termine",
		RowsImported:  inserted,
		RowsProcessed: result.RowsProcessed,
		NewAlerts:     result.NewAlerts,
	}, nil
}

func (s *WarehouseService) GenerateDemoTransactions(ctx context.Context, count int) (models.PipelineResponse, error) {
	count = normalizeLimit(count, 12, 100)

	clients, err := s.repo.ListClientSeeds(ctx)
	if err != nil {
		return models.PipelineResponse{}, err
	}

	merchants, err := s.repo.ListMerchantSeeds(ctx)
	if err != nil {
		return models.PipelineResponse{}, err
	}

	if len(clients) == 0 || len(merchants) == 0 {
		return models.PipelineResponse{}, &InputError{
			Message: "Aucune dimension client ou marchand disponible pour la generation.",
		}
	}

	items := generateDemoTransactions(clients, merchants, count)
	inserted, err := s.InsertStagingTransactions(ctx, items, "demo_generator")
	if err != nil {
		return models.PipelineResponse{}, err
	}

	result, err := s.ProcessStagingTransactions(ctx)
	if err != nil {
		return models.PipelineResponse{}, err
	}

	return models.PipelineResponse{
		Message:       "Transactions de demo generees",
		RowsGenerated: inserted,
		RowsProcessed: result.RowsProcessed,
		NewAlerts:     result.NewAlerts,
	}, nil
}

func (s *WarehouseService) InsertStagingTransactions(ctx context.Context, items []models.StagingTransaction, source string) (int, error) {
	return s.repo.InsertStagingTransactions(ctx, items, source)
}

func (s *WarehouseService) ProcessStagingTransactions(ctx context.Context) (models.ProcessingResult, error) {
	return s.repo.ProcessStagingTransactions(ctx)
}

func parseCSVTransactions(reader io.Reader) ([]models.StagingTransaction, error) {
	csvReader := csv.NewReader(reader)
	csvReader.TrimLeadingSpace = true
	csvReader.FieldsPerRecord = -1

	headers, err := csvReader.Read()
	if err == io.EOF {
		return nil, &InputError{Message: "Le fichier CSV est vide."}
	}
	if err != nil {
		return nil, &InputError{Message: fmt.Sprintf("Impossible de lire l'en-tete CSV: %v", err)}
	}

	headerIndex, err := buildHeaderIndex(headers)
	if err != nil {
		return nil, err
	}

	items := make([]models.StagingTransaction, 0)
	lineNumber := 1
	errorsFound := make([]string, 0)

	for {
		lineNumber++
		record, err := csvReader.Read()
		if err == io.EOF {
			break
		}
		if err != nil {
			return nil, &InputError{Message: fmt.Sprintf("Erreur lecture CSV ligne %d: %v", lineNumber, err)}
		}

		if isEmptyRecord(record) {
			continue
		}

		item, err := parseCSVRecord(record, headerIndex)
		if err != nil {
			errorsFound = append(errorsFound, fmt.Sprintf("ligne %d: %v", lineNumber, err))
			if len(errorsFound) >= 5 {
				break
			}
			continue
		}

		items = append(items, item)
	}

	if len(errorsFound) > 0 {
		return nil, &InputError{
			Message: "CSV invalide: " + strings.Join(errorsFound, " | "),
		}
	}

	if len(items) == 0 {
		return nil, &InputError{Message: "Aucune transaction exploitable n'a ete trouvee dans le CSV."}
	}

	return items, nil
}

func buildHeaderIndex(headers []string) (map[string]int, error) {
	aliases := map[string][]string{
		"transaction_id": {"transaction_id", "id_transaction"},
		"client_id":      {"client_id", "id_client"},
		"merchant_id":    {"merchant_id", "marchand_id", "id_marchand"},
		"amount":         {"amount", "montant"},
		"city":           {"ville_achat", "city", "purchase_city"},
		"transaction_date": {
			"transaction_date",
			"date_transaction",
		},
		"channel":           {"channel", "canal"},
		"currency":          {"currency", "devise"},
		"merchant_name":     {"merchant_name", "nom_marchand"},
		"merchant_category": {"merchant_category", "categorie_marchand"},
		"residence_city":    {"residence_city", "ville_residence"},
	}

	index := make(map[string]int)
	normalizedHeaders := make(map[string]int, len(headers))
	for i, header := range headers {
		normalizedHeaders[normalizeHeader(header)] = i
	}

	required := []string{
		"transaction_id",
		"client_id",
		"merchant_id",
		"amount",
		"city",
		"transaction_date",
	}

	for key, values := range aliases {
		for _, alias := range values {
			if idx, ok := normalizedHeaders[alias]; ok {
				index[key] = idx
				break
			}
		}
	}

	missing := make([]string, 0)
	for _, key := range required {
		if _, ok := index[key]; !ok {
			missing = append(missing, key)
		}
	}

	if len(missing) > 0 {
		return nil, &InputError{
			Message: "Colonnes CSV manquantes: " + strings.Join(missing, ", "),
		}
	}

	return index, nil
}

func parseCSVRecord(record []string, headerIndex map[string]int) (models.StagingTransaction, error) {
	transactionID := cell(record, headerIndex["transaction_id"])
	clientID := cell(record, headerIndex["client_id"])
	merchantID := cell(record, headerIndex["merchant_id"])
	amountRaw := cell(record, headerIndex["amount"])
	city := cell(record, headerIndex["city"])
	dateRaw := cell(record, headerIndex["transaction_date"])

	if transactionID == "" || clientID == "" || merchantID == "" || amountRaw == "" || city == "" || dateRaw == "" {
		return models.StagingTransaction{}, fmt.Errorf("colonnes obligatoires vides")
	}

	amount, err := parseCSVAmount(amountRaw)
	if err != nil {
		return models.StagingTransaction{}, fmt.Errorf("montant invalide")
	}

	transactionDate, err := parseCSVDate(dateRaw)
	if err != nil {
		return models.StagingTransaction{}, fmt.Errorf("date_transaction invalide")
	}

	return models.StagingTransaction{
		TransactionID:    transactionID,
		ClientID:         clientID,
		MerchantID:       merchantID,
		MerchantName:     optionalCell(record, headerIndex, "merchant_name"),
		MerchantCategory: optionalCell(record, headerIndex, "merchant_category"),
		Amount:           amount,
		City:             city,
		ResidenceCity:    optionalCell(record, headerIndex, "residence_city"),
		Channel:          defaultIfEmpty(optionalCell(record, headerIndex, "channel"), "WEB"),
		Currency:         defaultIfEmpty(optionalCell(record, headerIndex, "currency"), "MGA"),
		TransactionDate:  transactionDate,
	}, nil
}

func generateDemoTransactions(clients []models.ClientSeed, merchants []models.MerchantSeed, count int) []models.StagingTransaction {
	rng := rand.New(rand.NewSource(time.Now().UnixNano()))
	now := time.Now().UTC().Truncate(time.Second)
	burstClient := pickRandomClient(rng, clients)
	burstMerchant := pickRandomMerchant(rng, merchants)

	items := make([]models.StagingTransaction, 0, count)
	for i := range count {
		if count >= 6 && i >= count-3 {
			items = append(items, buildBurstTransaction(now, i, burstClient, burstMerchant))
			continue
		}

		switch i % 4 {
		case 0:
			items = append(items, buildNormalTransaction(rng, now, i, clients, merchants))
		case 1:
			items = append(items, buildHighAmountTransaction(rng, now, i, clients, merchants))
		case 2:
			items = append(items, buildBlacklistTransaction(rng, now, i, clients, merchants))
		default:
			items = append(items, buildNightTransaction(rng, now, i, clients, merchants))
		}
	}

	return items
}

func buildNormalTransaction(rng *rand.Rand, baseTime time.Time, index int, clients []models.ClientSeed, merchants []models.MerchantSeed) models.StagingTransaction {
	client := pickRandomClient(rng, clients)
	merchant := pickRandomMerchant(rng, merchants)
	amount := math.Max(50000, client.AverageBalance*(0.35+rng.Float64()*0.35))

	return models.StagingTransaction{
		TransactionID:    demoTransactionID(baseTime, index),
		ClientID:         client.ClientID,
		MerchantID:       merchant.MerchantID,
		MerchantName:     merchant.MerchantName,
		MerchantCategory: merchant.Category,
		Amount:           amount,
		City:             client.ResidenceCity,
		ResidenceCity:    client.ResidenceCity,
		Channel:          pickRandomValue(rng, []string{"POS", "MOBILE", "WEB"}),
		Currency:         "MGA",
		TransactionDate:  baseTime.Add(time.Duration(index) * 5 * time.Minute),
	}
}

func buildHighAmountTransaction(rng *rand.Rand, baseTime time.Time, index int, clients []models.ClientSeed, merchants []models.MerchantSeed) models.StagingTransaction {
	client := pickRandomClient(rng, clients)
	merchant := pickRandomMerchant(rng, merchants)
	amount := math.Max(1800000, client.AverageBalance*(2.4+rng.Float64()*1.2))

	return models.StagingTransaction{
		TransactionID:    demoTransactionID(baseTime, index),
		ClientID:         client.ClientID,
		MerchantID:       merchant.MerchantID,
		MerchantName:     merchant.MerchantName,
		MerchantCategory: merchant.Category,
		Amount:           amount,
		City:             randomCityDifferentFrom(rng, client.ResidenceCity),
		ResidenceCity:    client.ResidenceCity,
		Channel:          "WEB",
		Currency:         "MGA",
		TransactionDate:  baseTime.Add(time.Duration(index+1) * 11 * time.Minute),
	}
}

func buildBlacklistTransaction(rng *rand.Rand, baseTime time.Time, index int, clients []models.ClientSeed, merchants []models.MerchantSeed) models.StagingTransaction {
	client := pickBlacklistedClient(rng, clients)
	merchant := pickBlacklistedMerchant(rng, merchants)
	amount := math.Max(950000, client.AverageBalance*(1.1+rng.Float64()*0.8))

	return models.StagingTransaction{
		TransactionID:    demoTransactionID(baseTime, index),
		ClientID:         client.ClientID,
		MerchantID:       merchant.MerchantID,
		MerchantName:     merchant.MerchantName,
		MerchantCategory: merchant.Category,
		Amount:           amount,
		City:             randomCityDifferentFrom(rng, client.ResidenceCity),
		ResidenceCity:    client.ResidenceCity,
		Channel:          pickRandomValue(rng, []string{"WEB", "ATM"}),
		Currency:         "MGA",
		TransactionDate:  baseTime.Add(time.Duration(index+2) * 7 * time.Minute),
	}
}

func buildNightTransaction(rng *rand.Rand, baseTime time.Time, index int, clients []models.ClientSeed, merchants []models.MerchantSeed) models.StagingTransaction {
	client := pickRandomClient(rng, clients)
	merchant := pickRandomMerchant(rng, merchants)
	nightTime := time.Date(baseTime.Year(), baseTime.Month(), baseTime.Day(), 2+rng.Intn(2), rng.Intn(59), 0, 0, time.UTC)
	amount := math.Max(450000, client.AverageBalance*(0.9+rng.Float64()*0.9))

	return models.StagingTransaction{
		TransactionID:    demoTransactionID(baseTime, index),
		ClientID:         client.ClientID,
		MerchantID:       merchant.MerchantID,
		MerchantName:     merchant.MerchantName,
		MerchantCategory: merchant.Category,
		Amount:           amount,
		City:             client.ResidenceCity,
		ResidenceCity:    client.ResidenceCity,
		Channel:          "WEB",
		Currency:         "MGA",
		TransactionDate:  nightTime.Add(time.Duration(index) * time.Minute),
	}
}

func buildBurstTransaction(baseTime time.Time, index int, client models.ClientSeed, merchant models.MerchantSeed) models.StagingTransaction {
	return models.StagingTransaction{
		TransactionID:    demoTransactionID(baseTime, index),
		ClientID:         client.ClientID,
		MerchantID:       merchant.MerchantID,
		MerchantName:     merchant.MerchantName,
		MerchantCategory: merchant.Category,
		Amount:           math.Max(220000, client.AverageBalance*0.82),
		City:             client.ResidenceCity,
		ResidenceCity:    client.ResidenceCity,
		Channel:          "MOBILE",
		Currency:         "MGA",
		TransactionDate:  baseTime.Add(time.Duration(index) * time.Minute),
	}
}

func parseCSVAmount(raw string) (float64, error) {
	normalized := strings.ReplaceAll(strings.TrimSpace(raw), ",", ".")
	value, err := strconv.ParseFloat(normalized, 64)
	if err != nil || value <= 0 {
		return 0, fmt.Errorf("invalid amount")
	}

	return value, nil
}

func parseCSVDate(raw string) (time.Time, error) {
	layouts := []string{
		"2006-01-02 15:04:05",
		"2006-01-02T15:04:05",
		time.RFC3339,
		"2006-01-02",
		"02/01/2006 15:04:05",
		"02-01-2006 15:04:05",
	}

	value := strings.TrimSpace(raw)
	for _, layout := range layouts {
		parsed, err := time.Parse(layout, value)
		if err == nil {
			return parsed.UTC(), nil
		}
	}

	return time.Time{}, fmt.Errorf("invalid date")
}

func normalizeHeader(value string) string {
	value = strings.TrimSpace(strings.ToLower(value))
	replacer := strings.NewReplacer(" ", "_", "-", "_")
	return replacer.Replace(value)
}

func isEmptyRecord(record []string) bool {
	for _, item := range record {
		if strings.TrimSpace(item) != "" {
			return false
		}
	}

	return true
}

func cell(record []string, index int) string {
	if index < 0 || index >= len(record) {
		return ""
	}

	return strings.TrimSpace(record[index])
}

func optionalCell(record []string, headerIndex map[string]int, key string) string {
	index, ok := headerIndex[key]
	if !ok {
		return ""
	}

	return cell(record, index)
}

func defaultIfEmpty(value, fallback string) string {
	if value != "" {
		return value
	}

	return fallback
}

func demoTransactionID(baseTime time.Time, index int) string {
	return fmt.Sprintf("D%s%03d", baseTime.Format("060102150405"), index+1)
}

func pickRandomClient(rng *rand.Rand, clients []models.ClientSeed) models.ClientSeed {
	return clients[rng.Intn(len(clients))]
}

func pickRandomMerchant(rng *rand.Rand, merchants []models.MerchantSeed) models.MerchantSeed {
	return merchants[rng.Intn(len(merchants))]
}

func pickBlacklistedClient(rng *rand.Rand, clients []models.ClientSeed) models.ClientSeed {
	items := make([]models.ClientSeed, 0)
	for _, item := range clients {
		if item.Blacklisted {
			items = append(items, item)
		}
	}

	if len(items) == 0 {
		return pickRandomClient(rng, clients)
	}

	return items[rng.Intn(len(items))]
}

func pickBlacklistedMerchant(rng *rand.Rand, merchants []models.MerchantSeed) models.MerchantSeed {
	items := make([]models.MerchantSeed, 0)
	for _, item := range merchants {
		if item.Blacklisted {
			items = append(items, item)
		}
	}

	if len(items) == 0 {
		return pickRandomMerchant(rng, merchants)
	}

	return items[rng.Intn(len(items))]
}

func pickRandomValue(rng *rand.Rand, values []string) string {
	return values[rng.Intn(len(values))]
}

func randomCityDifferentFrom(rng *rand.Rand, current string) string {
	cities := []string{
		"Antananarivo",
		"Toamasina",
		"Mahajanga",
		"Fianarantsoa",
		"Antsirabe",
	}

	filtered := make([]string, 0, len(cities))
	for _, city := range cities {
		if city != current {
			filtered = append(filtered, city)
		}
	}

	if len(filtered) == 0 {
		return current
	}

	return pickRandomValue(rng, filtered)
}
