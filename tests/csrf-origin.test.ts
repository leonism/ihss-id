import { describe, expect, it } from 'vitest'
import { isAllowedOrigin } from '../server/utils/auth-contract'

describe('isAllowedOrigin', () => {
  it('rejects missing origin when app url configured', () => {
    expect(isAllowedOrigin(undefined, 'https://ihss.example.com')).toBe(false)
  })
  it('rejects the opaque null origin', () => {
    expect(isAllowedOrigin('null', 'https://ihss.example.com')).toBe(false)
  })
  it('rejects malformed origin', () => {
    expect(isAllowedOrigin('not-a-url', 'https://ihss.example.com')).toBe(false)
  })
  it('rejects referer-style URLs with a path', () => {
    expect(isAllowedOrigin('https://ihss.example.com/account', 'https://ihss.example.com')).toBe(false)
  })
  it('rejects mismatched host and port', () => {
    expect(isAllowedOrigin('https://ihss.example.com:444', 'https://ihss.example.com')).toBe(false)
  })
  it('rejects mismatched scheme', () => {
    expect(isAllowedOrigin('http://ihss.example.com', 'https://ihss.example.com')).toBe(false)
  })
  it('accepts exact configured HTTPS origin', () => {
    expect(isAllowedOrigin('https://ihss.example.com', 'https://ihss.example.com')).toBe(true)
  })
  it('accepts exact localhost development origin', () => {
    expect(isAllowedOrigin('http://localhost:3000', 'http://localhost:3000')).toBe(true)
  })
  it('rejects an empty configured application URL', () => {
    expect(isAllowedOrigin(undefined, '')).toBe(false)
    expect(isAllowedOrigin('https://ihss.example.com', '')).toBe(false)
  })
})
