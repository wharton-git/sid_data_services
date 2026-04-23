import axios from 'axios'

export interface DashboardSummary {
  totalTransactions: number
  fraudCount: number
  totalFraudAmount: number
  averageRiskScore: number
  urgentAlertCount: number
}

export interface UrgentAlert {
  transactionId: string
  clientName: string
  merchantName: string
  category: string
  amount: number
  city: string
  channel: string
  hour: number
  riskScore: number
  scoreDetail: string
  activeFlags: number
  statusLabel: string
  recommendedAction: string
  transactionDate: string
}

export interface MonthlyKPI {
  year: number
  month: number
  monthName: string
  quarterLabel: string
  totalTransactions: number
  fraudCount: number
  fraudAmount: number
  fraudRate: number
  averageRiskScore: number
}

export interface Transaction {
  transactionId: string
  clientId: string
  clientName: string
  merchantId: string
  merchantName: string
  category: string
  transactionDate: string
  amount: number
  city: string
  channel: string
  riskScore: number
  fraudFlag: boolean
  statusLabel: string
  riskProfile: string
}

export interface RiskyClient {
  clientId: string
  clientName: string
  city: string
  riskProfile: string
  blacklisted: boolean
  transactionCount: number
  fraudCount: number
  fraudRate: number
  averageScore: number
  maxScore: number
  totalAmount: number
}

export interface SuspiciousMerchant {
  merchantId: string
  merchantName: string
  category: string
  city: string
  blacklisted: boolean
  transactionCount: number
  fraudCount: number
  averageScore: number
  totalAmount: number
}

export interface PipelineResponse {
  message: string
  rows_imported?: number
  rows_generated?: number
  rows_processed: number
  new_alerts: number
}

const apiClient = axios.create({
  baseURL: import.meta.env.VITE_API_BASE_URL ?? 'http://localhost:8081/api',
  timeout: 15000,
})

async function request<T>(promise: Promise<{ data: T }>): Promise<T> {
  try {
    const response = await promise
    return response.data
  } catch (error) {
    if (axios.isAxiosError(error)) {
      const apiError = error.response?.data as { error?: string } | undefined
      throw new Error(apiError?.error ?? error.message)
    }

    throw error
  }
}

export const api = {
  getDashboardSummary: () =>
    request<DashboardSummary>(apiClient.get('/dashboard/summary')),
  getUrgentAlerts: () => request<UrgentAlert[]>(apiClient.get('/alerts/urgent?limit=8')),
  getMonthlyKPIs: () => request<MonthlyKPI[]>(apiClient.get('/kpis/monthly')),
  getTransactions: () => request<Transaction[]>(apiClient.get('/transactions?limit=12')),
  getRiskyClients: () => request<RiskyClient[]>(apiClient.get('/clients/risky?limit=6')),
  getSuspiciousMerchants: () =>
    request<SuspiciousMerchant[]>(apiClient.get('/merchants/suspicious?limit=6')),
  importTransactions: (file: File) => {
    const formData = new FormData()
    formData.append('file', file)

    return request<PipelineResponse>(
      apiClient.post('/import/transactions', formData, {
        headers: {
          'Content-Type': 'multipart/form-data',
        },
      }),
    )
  },
  generateTransactions: (count: number) =>
    request<PipelineResponse>(
      apiClient.post('/demo/generate-transactions', { count }),
    ),
}
