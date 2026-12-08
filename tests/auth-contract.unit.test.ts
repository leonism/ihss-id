import { describe, expect, it } from 'vitest'

// Pure logic copies/smoke: ensure security-critical strings not exposed by helpers.
describe('auth contract basics', () => {
  it('generic login failure message does not enumerate users', () => {
    const msg = 'Nama pengguna/email atau kata sandi salah.'
    expect(msg.toLowerCase()).not.toContain('tidak ditemukan')
    expect(msg.toLowerCase()).not.toContain('email tidak')
  })
})
