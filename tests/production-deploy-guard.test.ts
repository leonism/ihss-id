import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { describe, expect, it } from 'vitest'

const workflow = readFileSync(
  resolve(process.cwd(), '.github/workflows/production-deploy.yml'),
  'utf8',
)

function shellRunBlock(source: string): string {
  const lines = source.split(/\r?\n/)
  const start = lines.findIndex(line => /^\s{8}run:\s*\|\s*$/.test(line))
  if (start < 0) return ''

  const body: string[] = []
  for (const line of lines.slice(start + 1)) {
    if (line.trim() && !/^\s{10}/.test(line)) break
    body.push(line.replace(/^\s{10}/, ''))
  }
  return body.join('\n')
}

describe('manual production deployment guard', () => {
  it('passes dispatch inputs through environment variables, not shell interpolation', () => {
    expect(workflow).toContain('CONFIRM_TARGET: ${{ inputs.confirm_target }}')
    expect(workflow).toContain('CONFIRM_BACKUP: ${{ inputs.confirm_backup }}')

    const shell = shellRunBlock(workflow)
    expect(shell).not.toMatch(/\$\{\{/)
    expect(shell).toContain('test "$CONFIRM_TARGET" = "uitozuuuvypkqdnslsij"')
    expect(shell).toContain('test "$CONFIRM_BACKUP" = "BACKUP_VERIFIED"')
  })

  it('uses least-privilege token permissions and a bounded execution time', () => {
    expect(workflow).toContain('permissions:\n  contents: read')
    expect(workflow).toContain('timeout-minutes: 2')
  })

  it('remains a deliberate no-op with no deployment or remote migration command', () => {
    const shell = shellRunBlock(workflow)
    expect(shell).toMatch(/NO deployment/)
    expect(shell).toMatch(/NO remote Supabase changes/)
    expect(shell).not.toMatch(/\bwrangler\s+deploy\b/i)
    expect(shell).not.toMatch(/\bsupabase\s+(db\s+push|db\s+reset|migration\s+repair)\b/i)
  })
})
