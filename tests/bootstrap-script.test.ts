import { describe, expect, it } from 'vitest'
import fs from 'node:fs'

describe('bootstrap-super-admin script guards', () => {
  const s = fs.readFileSync('scripts/bootstrap-super-admin.mjs', 'utf8')
  it('pins expected project ref and requires explicit prod opt-in', () => {
    expect(s).toContain("EXPECTED_PROJECT_REF = 'uitozuuuvypkqdnslsij'")
    expect(s).toContain('BOOTSTRAP_ALLOW_PRODUCTION')
    expect(s).toContain('project ref does not match')
  })
  it('does not print secrets and preserves first_login on rerun', () => {
    expect(s).not.toContain('console.log(password')
    expect(s).not.toContain('console.log(key')
    expect(s).toContain('Preserve is_first_login on rerun')
  })
})
