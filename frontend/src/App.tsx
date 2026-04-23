import { useEffect, useRef, useState, type ReactNode, type RefObject } from 'react'
import {
  AlertTriangle,
  Building2,
  CreditCard,
  Download,
  LayoutDashboard,
  RefreshCcw,
  ShieldAlert,
  Sparkles,
  TrendingUp,
  Upload,
  Users,
} from 'lucide-react'

import {
  api,
  type DashboardSummary,
  type MonthlyKPI,
  type PipelineResponse,
  type RiskyClient,
  type SuspiciousMerchant,
  type Transaction,
  type UrgentAlert,
} from './api'

type DashboardData = {
  summary: DashboardSummary
  alerts: UrgentAlert[]
  monthly: MonthlyKPI[]
  transactions: Transaction[]
  riskyClients: RiskyClient[]
  suspiciousMerchants: SuspiciousMerchant[]
}

type FeedbackState = {
  tone: 'success' | 'error' | 'info'
  message: string
}

const numberFormatter = new Intl.NumberFormat('fr-FR')
const currencyFormatter = new Intl.NumberFormat('fr-FR', {
  style: 'currency',
  currency: 'MGA',
  maximumFractionDigits: 0,
})
const dateFormatter = new Intl.DateTimeFormat('fr-FR', {
  day: '2-digit',
  month: 'short',
  year: 'numeric',
})

async function fetchDashboardData(): Promise<DashboardData> {
  const [
    summary,
    alerts,
    monthly,
    transactions,
    riskyClients,
    suspiciousMerchants,
  ] = await Promise.all([
    api.getDashboardSummary(),
    api.getUrgentAlerts(),
    api.getMonthlyKPIs(),
    api.getTransactions(),
    api.getRiskyClients(),
    api.getSuspiciousMerchants(),
  ])

  return {
    summary,
    alerts,
    monthly,
    transactions,
    riskyClients,
    suspiciousMerchants,
  }
}

function App() {
  const [data, setData] = useState<DashboardData | null>(null)
  const [loading, setLoading] = useState(true)
  const [refreshing, setRefreshing] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [feedback, setFeedback] = useState<FeedbackState | null>(null)
  const [selectedFile, setSelectedFile] = useState<File | null>(null)
  const [generateCount, setGenerateCount] = useState(12)
  const [actionLoading, setActionLoading] = useState<'import' | 'generate' | null>(
    null,
  )
  const [refreshTick, setRefreshTick] = useState(0)
  const fileInputRef = useRef<HTMLInputElement | null>(null)

  useEffect(() => {
    let active = true

    async function loadDashboard() {
      if (data === null) {
        setLoading(true)
      } else {
        setRefreshing(true)
      }

      try {
        const nextData = await fetchDashboardData()
        if (!active) {
          return
        }

        setData(nextData)
        setError(null)
      } catch (loadError) {
        if (!active) {
          return
        }

        setError(
          loadError instanceof Error
            ? loadError.message
            : 'Impossible de charger les donnees de demonstration.',
        )
      } finally {
        if (active) {
          setLoading(false)
          setRefreshing(false)
        }
      }
    }

    loadDashboard()

    return () => {
      active = false
    }
  }, [refreshTick])

  async function handleImport() {
    if (!selectedFile) {
      setFeedback({
        tone: 'error',
        message: "Choisis d'abord un fichier CSV avant l'import.",
      })
      return
    }

    setActionLoading('import')
    setFeedback(null)

    try {
      const result = await api.importTransactions(selectedFile)
      setFeedback({
        tone: 'success',
        message: buildPipelineMessage(result),
      })
      setSelectedFile(null)
      if (fileInputRef.current) {
        fileInputRef.current.value = ''
      }
      setRefreshTick((value) => value + 1)
    } catch (actionError) {
      setFeedback({
        tone: 'error',
        message:
          actionError instanceof Error
            ? actionError.message
            : "L'import CSV a echoue.",
      })
    } finally {
      setActionLoading(null)
    }
  }

  async function handleGenerate() {
    setActionLoading('generate')
    setFeedback(null)

    try {
      const result = await api.generateTransactions(generateCount)
      setFeedback({
        tone: 'success',
        message: buildPipelineMessage(result),
      })
      setRefreshTick((value) => value + 1)
    } catch (actionError) {
      setFeedback({
        tone: 'error',
        message:
          actionError instanceof Error
            ? actionError.message
            : 'La generation de transactions a echoue.',
      })
    } finally {
      setActionLoading(null)
    }
  }

  return (
    <div
      data-theme="corporate"
      className="min-h-screen bg-base-200 bg-[radial-gradient(circle_at_top,rgba(19,95,119,0.12),transparent_30%),linear-gradient(180deg,var(--fallback-b2,oklch(var(--b2)))_0%,var(--fallback-b1,oklch(var(--b1)))_100%)]"
    >
      <main className="mx-auto flex min-h-screen w-full max-w-7xl flex-col gap-6 px-4 py-6 lg:px-8">
        <Hero refreshing={refreshing} />

        <PipelineActions
          actionLoading={actionLoading}
          feedback={feedback}
          fileInputRef={fileInputRef}
          generateCount={generateCount}
          onFileChange={setSelectedFile}
          onGenerate={handleGenerate}
          onGenerateCountChange={setGenerateCount}
          onImport={handleImport}
          selectedFile={selectedFile}
        />

        {loading ? (
          <LoadingState />
        ) : error || !data ? (
          <ErrorState message={error} />
        ) : (
          <DashboardContent data={data} />
        )}
      </main>
    </div>
  )
}

function Hero({ refreshing }: { refreshing: boolean }) {
  return (
    <section className="hero overflow-hidden rounded-[2rem] border border-base-300 bg-base-100 shadow-xl">
      <div className="hero-content grid w-full max-w-none gap-8 px-6 py-8 lg:grid-cols-[1.4fr_0.8fr] lg:px-10">
        <div className="space-y-5">
          <div className="flex flex-wrap items-center gap-3">
            <div className="badge badge-primary badge-outline gap-2 px-4 py-3">
              <LayoutDashboard className="size-4" />
              SID Data Services
            </div>
            {refreshing ? (
              <div className="badge badge-info badge-soft gap-2 px-4 py-3">
                <RefreshCcw className="size-4 animate-spin" />
                Rafraichissement
              </div>
            ) : null}
          </div>
          <div className="space-y-3">
            <h1 className="max-w-3xl text-4xl font-black leading-tight text-base-content lg:text-6xl">
              Démo fraude bancaire pilotée par le warehouse PostgreSQL
            </h1>
            <p className="max-w-2xl text-base text-base-content/70 lg:text-lg">
              Import CSV ou génération rapide, puis intégration en staging,
              traitement SQL, alimentation du warehouse et mise à jour immédiate
              du dashboard.
            </p>
          </div>
        </div>

        <div className="grid gap-4 self-start">
          <div className="card bg-gradient-to-br from-primary/15 via-base-100 to-secondary/10 shadow-md">
            <div className="card-body">
              <p className="text-sm uppercase tracking-[0.2em] text-base-content/60">
                Pipeline de démo
              </p>
              <div className="flex flex-wrap items-center gap-2 text-sm font-semibold">
                <span className="badge badge-primary badge-soft">CSV</span>
                <span className="badge badge-neutral badge-soft">Gin</span>
                <span className="badge badge-accent badge-soft">SQL ETL</span>
                <span className="badge badge-secondary badge-soft">Dashboard</span>
              </div>
            </div>
          </div>

          <div className="stats stats-vertical border border-base-300 bg-base-100 shadow-md lg:stats-horizontal">
            <div className="stat">
              <div className="stat-figure text-primary">
                <Upload className="size-6" />
              </div>
              <div className="stat-title">Scénario 1</div>
              <div className="stat-value text-lg">Import CSV</div>
              <div className="stat-desc">Pour raconter le pipeline SID</div>
            </div>
            <div className="stat">
              <div className="stat-figure text-accent">
                <Sparkles className="size-6" />
              </div>
              <div className="stat-title">Scénario 2</div>
              <div className="stat-value text-lg">Génération rapide</div>
              <div className="stat-desc">Pour faire évoluer les KPI en direct</div>
            </div>
          </div>
        </div>
      </div>
    </section>
  )
}

function PipelineActions({
  actionLoading,
  feedback,
  fileInputRef,
  generateCount,
  onFileChange,
  onGenerate,
  onGenerateCountChange,
  onImport,
  selectedFile,
}: {
  actionLoading: 'import' | 'generate' | null
  feedback: FeedbackState | null
  fileInputRef: RefObject<HTMLInputElement | null>
  generateCount: number
  onFileChange: (file: File | null) => void
  onGenerate: () => Promise<void>
  onGenerateCountChange: (value: number) => void
  onImport: () => Promise<void>
  selectedFile: File | null
}) {
  return (
    <section className="grid gap-6 xl:grid-cols-[1.1fr_0.9fr]">
      <div className="card border border-base-300 bg-base-100 shadow-xl">
        <div className="card-body gap-5">
          <SectionHeader
            title="Piloter le pipeline SID"
            subtitle="Charge un CSV ou injecte un lot de transactions crédibles pour faire bouger les KPI."
          />

          <div className="grid gap-4 lg:grid-cols-2">
            <div className="rounded-2xl border border-base-300 bg-base-200/50 p-4">
              <div className="mb-3 flex items-center gap-2 text-sm font-semibold">
                <Upload className="size-4 text-primary" />
                Import CSV
              </div>
              <input
                ref={fileInputRef}
                accept=".csv,text/csv"
                className="file-input file-input-bordered w-full"
                type="file"
                onChange={(event) => onFileChange(event.target.files?.[0] ?? null)}
              />
              <p className="mt-3 text-sm text-base-content/70">
                Format attendu: `transaction_id, client_id, merchant_id, amount,
                ville_achat, transaction_date`
              </p>
              <div className="mt-4 flex flex-wrap items-center justify-between gap-3">
                <span className="text-sm text-base-content/70">
                  {selectedFile ? selectedFile.name : 'Aucun fichier selectionne'}
                </span>
                <button
                  className="btn btn-primary"
                  disabled={actionLoading !== null || !selectedFile}
                  onClick={() => void onImport()}
                >
                  {actionLoading === 'import' ? (
                    <span className="loading loading-spinner loading-sm" />
                  ) : (
                    <Upload className="size-4" />
                  )}
                  Importer
                </button>
              </div>
            </div>

            <div className="rounded-2xl border border-base-300 bg-base-200/50 p-4">
              <div className="mb-3 flex items-center gap-2 text-sm font-semibold">
                <Sparkles className="size-4 text-secondary" />
                Génération rapide
              </div>
              <label className="form-control w-full">
                <span className="label-text mb-2 text-sm text-base-content/70">
                  Nombre de transactions à générer
                </span>
                <input
                  className="input input-bordered w-full"
                  max={100}
                  min={1}
                  type="number"
                  value={generateCount}
                  onChange={(event) =>
                    onGenerateCountChange(Number(event.target.value) || 1)
                  }
                />
              </label>
              <p className="mt-3 text-sm text-base-content/70">
                Le lot mélange transactions normales, montants élevés, cas
                blacklistés, horaires inhabituels et pics de fréquence.
              </p>
              <div className="mt-4 flex justify-end">
                <button
                  className="btn btn-secondary"
                  disabled={actionLoading !== null}
                  onClick={() => void onGenerate()}
                >
                  {actionLoading === 'generate' ? (
                    <span className="loading loading-spinner loading-sm" />
                  ) : (
                    <Sparkles className="size-4" />
                  )}
                  Générer des transactions
                </button>
              </div>
            </div>
          </div>
        </div>
      </div>

      <div className="grid gap-4">
        <div className="card border border-base-300 bg-base-100 shadow-xl">
          <div className="card-body">
            <div className="mb-2 flex items-center gap-2 text-sm font-semibold">
              <Download className="size-4 text-info" />
              Aide démo
            </div>
            <p className="text-sm text-base-content/70">
              Un exemple de CSV est disponible directement dans le frontend pour
              un test rapide.
            </p>
            <div className="mt-4">
              <a className="btn btn-outline btn-info btn-sm" href="/demo-transactions.csv">
                Télécharger un CSV exemple
              </a>
            </div>
          </div>
        </div>

        {feedback ? <FeedbackAlert feedback={feedback} /> : null}
      </div>
    </section>
  )
}

function FeedbackAlert({ feedback }: { feedback: FeedbackState }) {
  const toneClass =
    feedback.tone === 'success'
      ? 'alert-success'
      : feedback.tone === 'error'
        ? 'alert-error'
        : 'alert-info'

  return (
    <div className={`alert ${toneClass} shadow-lg`}>
      {feedback.tone === 'error' ? (
        <AlertTriangle className="size-5" />
      ) : (
        <ShieldAlert className="size-5" />
      )}
      <span>{feedback.message}</span>
    </div>
  )
}

function LoadingState() {
  return (
    <section className="grid gap-6">
      <div className="grid gap-4 md:grid-cols-2 xl:grid-cols-5">
        {Array.from({ length: 5 }).map((_, index) => (
          <div className="card border border-base-300 bg-base-100 shadow-sm" key={index}>
            <div className="card-body gap-3">
              <div className="skeleton h-4 w-28" />
              <div className="skeleton h-10 w-32" />
              <div className="skeleton h-3 w-20" />
            </div>
          </div>
        ))}
      </div>
      <div className="grid gap-6 xl:grid-cols-12">
        <div className="card border border-base-300 bg-base-100 shadow-sm xl:col-span-8">
          <div className="card-body gap-3">
            <div className="skeleton h-6 w-48" />
            <div className="skeleton h-72 w-full" />
          </div>
        </div>
        <div className="card border border-base-300 bg-base-100 shadow-sm xl:col-span-4">
          <div className="card-body gap-3">
            <div className="skeleton h-6 w-40" />
            <div className="skeleton h-72 w-full" />
          </div>
        </div>
      </div>
    </section>
  )
}

function ErrorState({ message }: { message: string | null }) {
  return (
    <div className="alert alert-error shadow-lg">
      <AlertTriangle className="size-5" />
      <div>
        <h2 className="font-bold">Connexion API impossible</h2>
        <p>{message ?? "Le frontend n'a pas pu recuperer les donnees du backend."}</p>
      </div>
    </div>
  )
}

function DashboardContent({ data }: { data: DashboardData }) {
  const maxFraudAmount = Math.max(...data.monthly.map((item) => item.fraudAmount), 1)

  return (
    <>
      <section className="grid gap-4 md:grid-cols-2 xl:grid-cols-5">
        <MetricCard
          icon={<CreditCard className="size-5" />}
          title="Transactions"
          value={numberFormatter.format(data.summary.totalTransactions)}
          tone="primary"
        />
        <MetricCard
          icon={<ShieldAlert className="size-5" />}
          title="Fraudes détectées"
          value={numberFormatter.format(data.summary.fraudCount)}
          tone="error"
        />
        <MetricCard
          icon={<TrendingUp className="size-5" />}
          title="Montant fraudé"
          value={currencyFormatter.format(data.summary.totalFraudAmount)}
          tone="warning"
        />
        <MetricCard
          icon={<Users className="size-5" />}
          title="Score moyen"
          value={data.summary.averageRiskScore.toFixed(1)}
          tone="info"
        />
        <MetricCard
          icon={<AlertTriangle className="size-5" />}
          title="Alertes urgentes"
          value={numberFormatter.format(data.summary.urgentAlertCount)}
          tone="secondary"
        />
      </section>

      <section className="grid gap-6 xl:grid-cols-12">
        <div className="card border border-base-300 bg-base-100 shadow-xl xl:col-span-8">
          <div className="card-body">
            <SectionHeader
              title="Alertes urgentes"
              subtitle="Transactions priorisées issues de la vue analytique SQL"
              badge={`${data.alerts.length} lignes`}
            />
            <div className="overflow-x-auto">
              <table className="table table-zebra">
                <thead>
                  <tr>
                    <th>ID</th>
                    <th>Client</th>
                    <th>Marchand</th>
                    <th>Montant</th>
                    <th>Canal</th>
                    <th>Score</th>
                    <th>Date</th>
                  </tr>
                </thead>
                <tbody>
                  {data.alerts.map((alert) => (
                    <tr key={alert.transactionId}>
                      <td className="font-semibold">{alert.transactionId}</td>
                      <td>{alert.clientName}</td>
                      <td>{alert.merchantName}</td>
                      <td>{currencyFormatter.format(alert.amount)}</td>
                      <td>
                        <span className="badge badge-ghost">{alert.channel}</span>
                      </td>
                      <td>
                        <span className="badge badge-error badge-soft">
                          {alert.riskScore}
                        </span>
                      </td>
                      <td>{dateFormatter.format(new Date(alert.transactionDate))}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </div>
        </div>

        <div className="card border border-base-300 bg-base-100 shadow-xl xl:col-span-4">
          <div className="card-body">
            <SectionHeader
              title="Clients risqués"
              subtitle="Top clients avec historique de fraude"
            />
            <div className="space-y-3">
              {data.riskyClients.map((client) => (
                <div
                  className="rounded-2xl border border-base-300 bg-base-200/60 p-4"
                  key={client.clientId}
                >
                  <div className="flex items-start justify-between gap-3">
                    <div>
                      <p className="font-semibold">{client.clientName}</p>
                      <p className="text-sm text-base-content/70">
                        {client.city} • {client.riskProfile}
                      </p>
                    </div>
                    {client.blacklisted ? (
                      <span className="badge badge-error badge-outline">
                        blacklisté
                      </span>
                    ) : null}
                  </div>
                  <div className="mt-3 flex flex-wrap gap-2 text-sm">
                    <span className="badge badge-warning badge-soft">
                      {client.fraudCount} fraudes
                    </span>
                    <span className="badge badge-info badge-soft">
                      max {client.maxScore}
                    </span>
                    <span className="badge badge-neutral badge-soft">
                      {client.fraudRate.toFixed(1)}%
                    </span>
                  </div>
                </div>
              ))}
            </div>
          </div>
        </div>

        <div className="card border border-base-300 bg-base-100 shadow-xl xl:col-span-5">
          <div className="card-body">
            <SectionHeader
              title="KPIs mensuels"
              subtitle="Vue condensée des périodes de fraude"
            />
            <div className="space-y-4">
              {data.monthly.map((item) => (
                <div className="space-y-2" key={`${item.year}-${item.month}`}>
                  <div className="flex items-center justify-between gap-4 text-sm">
                    <div>
                      <p className="font-semibold">
                        {item.monthName} {item.year}
                      </p>
                      <p className="text-base-content/70">
                        {item.fraudCount} fraudes • score{' '}
                        {item.averageRiskScore.toFixed(1)}
                      </p>
                    </div>
                    <span className="font-semibold">
                      {currencyFormatter.format(item.fraudAmount)}
                    </span>
                  </div>
                  <progress
                    className="progress progress-error w-full"
                    value={item.fraudAmount}
                    max={maxFraudAmount}
                  />
                </div>
              ))}
            </div>
          </div>
        </div>

        <div className="card border border-base-300 bg-base-100 shadow-xl xl:col-span-7">
          <div className="card-body">
            <SectionHeader
              title="Marchands suspects"
              subtitle="Concentration de fraude par marchand"
            />
            <div className="grid gap-3 md:grid-cols-2">
              {data.suspiciousMerchants.map((merchant) => (
                <div
                  className="rounded-2xl border border-base-300 bg-base-200/60 p-4"
                  key={merchant.merchantId}
                >
                  <div className="flex items-start justify-between gap-3">
                    <div>
                      <p className="font-semibold">{merchant.merchantName}</p>
                      <p className="text-sm text-base-content/70">
                        {merchant.category} • {merchant.city}
                      </p>
                    </div>
                    <Building2 className="mt-0.5 size-5 text-secondary" />
                  </div>
                  <div className="mt-4 flex flex-wrap gap-2 text-sm">
                    <span className="badge badge-error badge-soft">
                      {merchant.fraudCount} fraudes
                    </span>
                    <span className="badge badge-info badge-soft">
                      {merchant.averageScore.toFixed(1)} score
                    </span>
                    {merchant.blacklisted ? (
                      <span className="badge badge-error badge-outline">
                        blacklisté
                      </span>
                    ) : null}
                  </div>
                </div>
              ))}
            </div>
          </div>
        </div>

        <div className="card border border-base-300 bg-base-100 shadow-xl xl:col-span-12">
          <div className="card-body">
            <SectionHeader
              title="Transactions enrichies"
              subtitle="Lecture directe de la vue SQL principale pour la démonstration"
              badge={`${data.transactions.length} lignes`}
            />
            <div className="overflow-x-auto">
              <table className="table table-pin-rows table-zebra">
                <thead>
                  <tr>
                    <th>ID</th>
                    <th>Date</th>
                    <th>Client</th>
                    <th>Marchand</th>
                    <th>Montant</th>
                    <th>Profil</th>
                    <th>Statut</th>
                    <th>Score</th>
                  </tr>
                </thead>
                <tbody>
                  {data.transactions.map((transaction) => (
                    <tr key={transaction.transactionId}>
                      <td className="font-semibold">{transaction.transactionId}</td>
                      <td>
                        {dateFormatter.format(new Date(transaction.transactionDate))}
                      </td>
                      <td>{transaction.clientName}</td>
                      <td>{transaction.merchantName}</td>
                      <td>{currencyFormatter.format(transaction.amount)}</td>
                      <td>
                        <span className="badge badge-ghost">
                          {transaction.riskProfile}
                        </span>
                      </td>
                      <td>{transaction.statusLabel}</td>
                      <td>
                        <span className={riskBadgeClass(transaction.riskScore)}>
                          {transaction.riskScore}
                        </span>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </div>
        </div>
      </section>
    </>
  )
}

function MetricCard({
  icon,
  title,
  value,
  tone,
}: {
  icon: ReactNode
  title: string
  value: string
  tone: 'primary' | 'error' | 'warning' | 'info' | 'secondary'
}) {
  return (
    <div className="card border border-base-300 bg-base-100 shadow-lg">
      <div className="card-body gap-3">
        <div className={`badge badge-${tone} badge-soft w-fit gap-2 px-3 py-3`}>
          {icon}
          {title}
        </div>
        <p className="text-3xl font-black text-base-content">{value}</p>
        <p className="text-sm text-base-content/60">Vue synthétique de la démo</p>
      </div>
    </div>
  )
}

function SectionHeader({
  title,
  subtitle,
  badge,
}: {
  title: string
  subtitle: string
  badge?: string
}) {
  return (
    <div className="mb-4 flex flex-col gap-3 md:flex-row md:items-start md:justify-between">
      <div>
        <h2 className="text-xl font-bold">{title}</h2>
        <p className="text-sm text-base-content/70">{subtitle}</p>
      </div>
      {badge ? <span className="badge badge-outline">{badge}</span> : null}
    </div>
  )
}

function riskBadgeClass(score: number) {
  if (score >= 80) {
    return 'badge badge-error badge-soft'
  }

  if (score >= 60) {
    return 'badge badge-warning badge-soft'
  }

  return 'badge badge-info badge-soft'
}

function buildPipelineMessage(result: PipelineResponse) {
  const importedOrGenerated = result.rows_imported ?? result.rows_generated ?? 0

  return `${result.message} • ${importedOrGenerated} lignes envoyees en staging • ${result.rows_processed} lignes integrees • ${result.new_alerts} nouvelles alertes`
}

export default App
