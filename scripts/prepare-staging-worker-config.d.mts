export const PRODUCTION_PROJECT_REF: string
export const PRODUCTION_WORKER_NAME: string
export const STAGING_WORKER_NAME: string
export const STAGING_RATE_LIMITER_NAME: string
export const STAGING_APP_ENV: string

export interface StagingWorkerBaseConfig {
  name?: string
  vars?: Record<string, unknown>
  services?: Array<{ binding: string; service: string }>
  [key: string]: unknown
}

export interface StagingWorkerOptions {
  appEnv: string
  appUrl: string
  supabaseUrl: string
  anonKey: string
}

export function buildStagingWorkerConfig(
  base: StagingWorkerBaseConfig,
  options: StagingWorkerOptions,
): StagingWorkerBaseConfig & { name: string; services: Array<{ binding: string; service: string }> }
