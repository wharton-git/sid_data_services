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

type PipelineMode = 'import' | 'generate'

type PipelineRun = {
  mode: PipelineMode
  fileName?: string
  requestedCount?: number
  result: PipelineResponse
  happenedAt: Date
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
const dateTimeFormatter = new Intl.DateTimeFormat('fr-FR', {
  day: '2-digit',
  month: 'short',
  hour: '2-digit',
  minute: '2-digit',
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
  const [lastRun, setLastRun] = useState<PipelineRun | null>(null)
  const [selectedFile, setSelectedFile] = useState<File | null>(null)
  const [generateCount, setGenerateCount] = useState(12)
  const [actionLoading, setActionLoading] = useState<'import' | 'generate' | null>(
    null,
  )
  const [refreshTick, setRefreshTick] = useState(0)
  const hasLoadedOnceRef = useRef(false)
  const fileInputRef = useRef<HTMLInputElement | null>(null)

  useEffect(() => {
    let active = true

    async function loadDashboard() {
      if (!hasLoadedOnceRef.current) {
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
        hasLoadedOnceRef.current = true
      } catch (loadError) {
        if (!active) {
          return
        }

        setError(
          loadError instanceof Error
            ? loadError.message
            : 'Impossible de charger les données du tableau de bord.',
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
      const fileName = selectedFile.name

      setFeedback({
        tone: 'success',
        message: buildPipelineMessage(result, 'import'),
      })
      setLastRun({
        mode: 'import',
        fileName,
        result,
        happenedAt: new Date(),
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
      const requestedCount = clampGenerateCount(generateCount)
      const result = await api.generateTransactions(requestedCount)

      setFeedback({
        tone: 'success',
        message: buildPipelineMessage(result, 'generate'),
      })
      setLastRun({
        mode: 'generate',
        requestedCount,
        result,
        happenedAt: new Date(),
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
          lastRun={lastRun}
          onFileChange={setSelectedFile}
          onGenerate={handleGenerate}
          onGenerateCountChange={(value) => setGenerateCount(clampGenerateCount(value))}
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
              Centre de supervision SID
            </div>
            {refreshing ? (
              <div className="badge badge-info badge-soft gap-2 px-4 py-3">
                <RefreshCcw className="size-4 animate-spin" />
                Synchronisation en cours
              </div>
            ) : null}
          </div>
          <div className="space-y-3">
            <h1 className="max-w-3xl text-4xl font-black leading-tight text-base-content lg:text-6xl">
              Supervision des transactions et pilotage du risque en temps réel
            </h1>
            <p className="max-w-2xl text-base text-base-content/70 lg:text-lg">
              Centralisez les imports de transactions, exécutez des simulations
              contrôlées et suivez immédiatement l'évolution des alertes et des
              indicateurs de conformité.
            </p>
          </div>
        </div>

        <div className="grid gap-4 self-start">
          <div className="card bg-gradient-to-br from-primary/15 via-base-100 to-secondary/10 shadow-md">
            <div className="card-body">
              <p className="text-sm uppercase tracking-[0.2em] text-base-content/60">
                Chaîne de traitement
              </p>
              <div className="flex flex-wrap items-center gap-2 text-sm font-semibold">
                <span className="badge badge-primary badge-soft">CSV</span>
                <span className="badge badge-neutral badge-soft">Gin</span>
                <span className="badge badge-accent badge-soft">Contrôles ETL</span>
                <span className="badge badge-secondary badge-soft">Analyse temps réel</span>
              </div>
            </div>
          </div>

          <div className="stats stats-vertical border border-base-300 bg-base-100 shadow-md lg:stats-horizontal">
            <div className="stat">
              <div className="stat-figure text-primary">
                <Upload className="size-6" />
              </div>
              <div className="stat-title">Canal d'entrée</div>
              <div className="stat-value text-lg">Import de transactions</div>
              <div className="stat-desc">Contrôle, staging et intégration</div>
            </div>
            <div className="stat">
              <div className="stat-figure text-accent">
                <Sparkles className="size-6" />
              </div>
              <div className="stat-title">Jeu de test</div>
              <div className="stat-value text-lg">Simulation contrôlée</div>
              <div className="stat-desc">Injection rapide et suivi immédiat</div>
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
  lastRun,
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
  lastRun: PipelineRun | null
  onFileChange: (file: File | null) => void
  onGenerate: () => Promise<void>
  onGenerateCountChange: (value: number) => void
  onImport: () => Promise<void>
  selectedFile: File | null
}) {
  return (
    <section className="grid gap-6 xl:grid-cols-[1fr_1fr_0.9fr]">
      <div className="card border border-primary/20 bg-gradient-to-br from-primary/10 via-base-100 to-base-100 shadow-xl">
        <div className="card-body gap-5">
          <SectionHeader
            title="Import de transactions"
            subtitle="Chargez un fichier CSV, contrôlez l'intégration en staging et consolidez immédiatement les données dans le référentiel analytique."
          />
          <ScenarioBadgeRow
            items={[
              'Fichier source',
              'Staging PostgreSQL',
              'Contrôles ETL',
              'Indicateurs actualisés',
            ]}
            tone="primary"
          />
          <div className="space-y-3 text-sm text-base-content/75">
            <p>
              Ce parcours est adapté aux imports opérationnels, aux reprises de
              données et aux contrôles d'intégration.
            </p>
            <ScenarioHighlights
              items={[
                "Vérifie le format d'entrée et la cohérence des colonnes attendues.",
                'Trace le passage des enregistrements par la staging table.',
                'Met à jour les alertes, les agrégats et les vues analytiques de référence.',
              ]}
            />
          </div>
          <div className="rounded-[1.5rem] border border-primary/20 bg-base-100/80 p-5">
            <div className="mb-3 flex items-center gap-2 text-sm font-semibold">
              <Upload className="size-4 text-primary" />
              Sélectionner un fichier de transactions
            </div>
            <input
              ref={fileInputRef}
              accept=".csv,text/csv"
              className="file-input file-input-bordered w-full"
              type="file"
              onChange={(event) => onFileChange(event.target.files?.[0] ?? null)}
            />
            <p className="mt-3 text-sm text-base-content/70">
              Colonnes minimales requises : `transaction_id`, `client_id`,
              `merchant_id`, `amount`, `ville_achat`, `transaction_date`.
            </p>
            <p className="mt-2 text-sm text-base-content/60">
              Le modèle fourni inclut également `merchant_name`,
              `merchant_category`, `residence_city`, `channel` et `currency`.
            </p>
            <div className="mt-4 flex flex-wrap items-center gap-3">
              <a className="btn btn-outline btn-primary btn-sm" href="/demo-transactions.csv">
                <Download className="size-4" />
                Télécharger un modèle CSV
              </a>
              <span className="text-sm text-base-content/70">
                {selectedFile ? selectedFile.name : 'Aucun fichier sélectionné'}
              </span>
            </div>
            <div className="mt-5 flex justify-end">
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
                Exécuter l'import
              </button>
            </div>
          </div>
        </div>
      </div>

      <div className="card border border-secondary/20 bg-gradient-to-br from-secondary/10 via-base-100 to-base-100 shadow-xl">
        <div className="card-body gap-5">
          <SectionHeader
            title="Simulation contrôlée"
            subtitle="Générez un volume maîtrisé de transactions de test pour mesurer immédiatement l'effet sur les alertes et les indicateurs."
          />
          <ScenarioBadgeRow
            items={[
              'Jeu de test',
              'Profils variés',
              'Règles de scoring',
              'Mise à jour immédiate',
            ]}
            tone="secondary"
          />
          <div className="space-y-3 text-sm text-base-content/75">
            <p>
              Ce parcours permet d'alimenter rapidement l'environnement sans
              dépendre d'un fichier externe.
            </p>
            <ScenarioHighlights
              items={[
                "Produit un lot cohérent d'opérations standards et d'opérations sensibles.",
                'Peut inclure des montants élevés, des cas blacklistés et des anomalies horaires.',
                'Répercute immédiatement les résultats dans les alertes et les tableaux de synthèse.',
              ]}
            />
          </div>
          <div className="rounded-[1.5rem] border border-secondary/20 bg-base-100/80 p-5">
            <div className="mb-3 flex items-center gap-2 text-sm font-semibold">
              <Sparkles className="size-4 text-secondary" />
              Générer un lot de transactions de test
            </div>
            <div className="flex flex-wrap gap-2">
              {[12, 25, 50].map((preset) => (
                <button
                  className={
                    generateCount === preset
                      ? 'btn btn-secondary btn-sm'
                      : 'btn btn-outline btn-secondary btn-sm'
                  }
                  key={preset}
                  type="button"
                  onClick={() => onGenerateCountChange(preset)}
                >
                  {preset} lignes
                </button>
              ))}
            </div>
            <label className="form-control mt-4 w-full">
              <span className="label-text mb-2 text-sm text-base-content/70">
                Volume à générer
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
              Le lot peut inclure des opérations normales, des montants
              atypiques, des canaux nocturnes et des contreparties surveillées.
            </p>
            <div className="mt-5 flex justify-end">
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
                Lancer la simulation
              </button>
            </div>
          </div>
        </div>
      </div>

      <div className="grid gap-4">
        <DemoGuideCard />
        <LastRunCard lastRun={lastRun} />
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

function ScenarioBadgeRow({
  items,
  tone,
}: {
  items: string[]
  tone: 'primary' | 'secondary'
}) {
  return (
    <div className="flex flex-wrap gap-2">
      {items.map((item) => (
        <span
          className={
            tone === 'primary'
              ? 'badge badge-primary badge-soft'
              : 'badge badge-secondary badge-soft'
          }
          key={item}
        >
          {item}
        </span>
      ))}
    </div>
  )
}

function ScenarioHighlights({ items }: { items: string[] }) {
  return (
    <div className="space-y-2">
      {items.map((item) => (
        <div className="flex gap-3" key={item}>
          <ShieldAlert className="mt-0.5 size-4 shrink-0 text-base-content/50" />
          <p>{item}</p>
        </div>
      ))}
    </div>
  )
}

function DemoGuideCard() {
  return (
    <div className="card border border-base-300 bg-base-100 shadow-xl">
      <div className="card-body gap-4">
        <SectionHeader
          title="Guide d'utilisation"
          subtitle="Choisissez le traitement adapté au contexte opérationnel"
        />
        <div className="rounded-2xl border border-base-300 bg-base-200/60 p-4">
          <p className="text-sm font-semibold text-base-content">Import CSV</p>
          <p className="mt-1 text-sm text-base-content/70">
            Recommandé pour les flux entrants, les contrôles qualité et les
            revues d'intégration.
          </p>
        </div>
        <div className="rounded-2xl border border-base-300 bg-base-200/60 p-4">
          <p className="text-sm font-semibold text-base-content">
            Simulation contrôlée
          </p>
          <p className="mt-1 text-sm text-base-content/70">
            Recommandée pour alimenter rapidement l'environnement et observer
            l'impact sur les indicateurs en quelques secondes.
          </p>
        </div>
      </div>
    </div>
  )
}

function LastRunCard({ lastRun }: { lastRun: PipelineRun | null }) {
  if (!lastRun) {
    return (
      <div className="card border border-base-300 bg-base-100 shadow-xl">
        <div className="card-body gap-4">
          <SectionHeader
            title="Dernier traitement"
            subtitle="Exécutez un traitement pour afficher un récapitulatif consolidé"
          />
          <div className="rounded-2xl border border-dashed border-base-300 bg-base-200/40 p-4 text-sm text-base-content/70">
            Aucun traitement n'a encore été exécuté pendant cette session.
          </div>
        </div>
      </div>
    )
  }

  return (
    <div className="card border border-base-300 bg-base-100 shadow-xl">
      <div className="card-body gap-4">
        <SectionHeader
          title="Dernier traitement"
          subtitle={buildRunNarrative(lastRun)}
          badge={dateTimeFormatter.format(lastRun.happenedAt)}
        />
        <div className="rounded-2xl border border-base-300 bg-base-200/60 p-4">
          <div className="flex flex-wrap items-center justify-between gap-3">
            <div>
              <p className="text-sm uppercase tracking-[0.18em] text-base-content/50">
                {lastRun.mode === 'import' ? 'Import CSV' : 'Simulation contrôlée'}
              </p>
              <p className="mt-1 text-lg font-bold text-base-content">
                {buildOutcomeHeadline(lastRun)}
              </p>
            </div>
            <span
              className={
                lastRun.mode === 'import'
                  ? 'badge badge-primary badge-soft'
                  : 'badge badge-secondary badge-soft'
              }
            >
              {runSourceLabel(lastRun)}
            </span>
          </div>
          <div className="mt-4 grid gap-3 sm:grid-cols-3">
            <RunMetric
              label="Entrées staging"
              value={numberFormatter.format(processedInputCount(lastRun.result))}
            />
            <RunMetric
              label="Enregistrements intégrés"
              value={numberFormatter.format(lastRun.result.rows_processed)}
            />
            <RunMetric
              label="Nouvelles alertes"
              value={numberFormatter.format(lastRun.result.new_alerts)}
            />
          </div>
        </div>
      </div>
    </div>
  )
}

function RunMetric({ label, value }: { label: string; value: string }) {
  return (
    <div className="rounded-xl bg-base-100 p-3 shadow-sm">
      <p className="text-xs uppercase tracking-[0.18em] text-base-content/45">
        {label}
      </p>
      <p className="mt-2 text-2xl font-black text-base-content">{value}</p>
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
        <h2 className="font-bold">Service temporairement indisponible</h2>
        <p>{message ?? "L'interface n'a pas pu récupérer les données du service."}</p>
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
          title="Risque moyen"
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
              subtitle="Opérations à examiner en priorité selon les règles de scoring"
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
              title="Clients sous surveillance"
              subtitle="Comptes présentant les niveaux d'exposition les plus élevés"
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
              title="Indicateurs mensuels"
              subtitle="Synthèse des volumes, fraudes et scores par période"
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
              title="Marchands à surveiller"
              subtitle="Concentration du risque par contrepartie marchande"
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
              title="Transactions consolidées"
              subtitle="Lecture directe de la vue analytique principale"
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
        <p className="text-sm text-base-content/60">Vue synthétique actualisée</p>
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

function processedInputCount(result: PipelineResponse) {
  return result.rows_imported ?? result.rows_generated ?? 0
}

function clampGenerateCount(value: number) {
  if (!Number.isFinite(value) || value <= 0) {
    return 1
  }

  if (value > 100) {
    return 100
  }

  return Math.round(value)
}

function runSourceLabel(lastRun: PipelineRun) {
  if (lastRun.mode === 'import') {
    return lastRun.fileName ?? 'fichier CSV'
  }

  return `${lastRun.requestedCount ?? processedInputCount(lastRun.result)} enregistrements demandés`
}

function buildOutcomeHeadline(lastRun: PipelineRun) {
  if (lastRun.mode === 'import') {
    return 'Import de transactions traité avec succès'
  }

  return 'Simulation de transactions exécutée avec succès'
}

function buildRunNarrative(lastRun: PipelineRun) {
  if (lastRun.mode === 'import') {
    return "Le flux CSV a été contrôlé, intégré en staging puis consolidé dans les vues analytiques."
  }

  return "Un lot de transactions de test a été injecté et pris en compte par les indicateurs de risque."
}

function buildPipelineMessage(
  result: PipelineResponse,
  mode: PipelineMode,
) {
  const importedOrGenerated = processedInputCount(result)
  const prefix =
    mode === 'import'
      ? 'Import de transactions terminé'
      : 'Simulation de transactions terminée'

  return `${prefix} • ${importedOrGenerated} enregistrements reçus • ${result.rows_processed} enregistrements intégrés • ${result.new_alerts} nouvelles alertes`
}

export default App
