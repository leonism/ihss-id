import { afterAll, beforeAll, beforeEach, describe, expect, it, vi } from 'vitest'
import { createServer, type ViteDevServer } from 'vite'
import vuePlugin from '@vitejs/plugin-vue'
import * as Vue from 'vue'
import { readFileSync } from 'node:fs'
import { parse, compileTemplate, compileScript } from '@vue/compiler-sfc'
import { transform } from 'esbuild'

let server: ViteDevServer
let component: any
let root: HTMLElement
let app: Vue.App
const fetchMock = vi.fn()
const session = Vue.ref({ user: { is_super_admin: false }, permissions: ['user.create'] })

beforeAll(async () => {
  Object.assign(globalThis, {
    ref: Vue.ref, reactive: Vue.reactive, computed: Vue.computed, onMounted: Vue.onMounted, nextTick: Vue.nextTick,
    useAuthSession: () => session, useCookie: () => ({ value: 'csrf-token' }), $fetch: fetchMock,
  })
  server = await createServer({ configFile: false, plugins: [vuePlugin()], server: { middlewareMode: true }, appType: 'custom' })
  component = (await server.ssrLoadModule('/app/pages/admin/users/new.vue')).default
  const descriptor = parse(readFileSync('app/pages/admin/users/new.vue', 'utf8')).descriptor
  const result = compileTemplate({ source: descriptor.template!.content, filename: 'new.vue', id: 'invite-test', compilerOptions: { mode: 'function', expressionPlugins: ['typescript'], bindingMetadata: compileScript(descriptor, { id: 'invite-test' }).bindings } })
  component.render = new Function('Vue', (await transform(result.code, { loader: 'ts' })).code)(Vue)
})
afterAll(async () => { app?.unmount(); await server.close() })
beforeEach(async () => {
  app?.unmount()
  localStorage.clear()
  root = document.createElement('div')
  document.body.append(root)
  fetchMock.mockReset()
  fetchMock.mockImplementation(async (url: string) => ({ data: url.includes('facilities') ? [{ id: 'f1', name: 'Facility', facility_code: 'F1' }] : [], meta: { pagination: { total_pages: 1 } } }))
  app = Vue.createApp(component)
  app.provide(Vue.ssrContextKey, { modules: new Set() })
  app.component('NuxtLink', { template: '<a><slot /></a>' })
  app.mount(root)
  await Vue.nextTick()
  await new Promise(resolve => setTimeout(resolve, 0))
})
async function input(selector: string, value: string) {
  const element = root.querySelector(selector) as HTMLInputElement
  element.value = value
  element.dispatchEvent(new Event('input', { bubbles: true }))
  element.dispatchEvent(new Event('change', { bubbles: true }))
  await Vue.nextTick()
}
async function submit() {
  root.querySelector('form')!.dispatchEvent(new Event('submit', { bubbles: true, cancelable: true }))
  await Vue.nextTick()
  await new Promise(resolve => setTimeout(resolve, 0))
}
async function fill() {
  await input('#username', 'person')
  await input('#full-name', 'Person')
  await input('#email', 'person@example.com')
  await input('#role', 'FIELD_ENGINEER')
}

describe('invitation form behavior', () => {
  it('loads one page of active facilities and validates fields before submission', async () => {
    expect(fetchMock).toHaveBeenCalledTimes(2)
    expect(fetchMock).toHaveBeenCalledWith('/api/v1/facilities', { query: { page: 1, page_size: 100, is_active: 'true' }, retry: 0 })
    await submit()
    expect(root.textContent).toContain('Username harus')
    expect(root.textContent).toContain('Nama wajib')
    expect(fetchMock).toHaveBeenCalledTimes(2)
  })
  it('shows warnings and sends CSRF and idempotency headers without retries', async () => {
    await fill()
    fetchMock.mockResolvedValueOnce({ data: { warnings: ['NO_ACTIVE_ASSIGNMENTS'] } })
    await submit()
    expect(root.textContent).toContain('No active facility assignments')
    expect(fetchMock).toHaveBeenLastCalledWith('/api/v1/users', expect.objectContaining({ retry: 0, headers: expect.objectContaining({ 'x-csrf-token': 'csrf-token', 'Idempotency-Key': expect.any(String) }) }))
  })
  it('checks an in-progress request only on demand with the same key', async () => {
    await fill()
    fetchMock.mockRejectedValueOnce({ statusCode: 409, data: { error: { code: 'IN_PROGRESS' } } })
    await submit()
    const first = fetchMock.mock.calls.at(-1)![1].headers['Idempotency-Key']
    expect(root.textContent).toContain('Request is still processing')
    fetchMock.mockResolvedValueOnce({ data: {} })
    const button = [...root.querySelectorAll('button')].find(b => b.textContent?.includes('Check again'))!
    button.click()
    await Vue.nextTick()
    await new Promise(resolve => setTimeout(resolve, 0))
    expect(fetchMock.mock.calls.at(-1)![1].headers['Idempotency-Key']).toBe(first)
  })
  it('shows duplicate record feedback', async () => {
    await fill()
    fetchMock.mockRejectedValueOnce({ statusCode: 409, data: { error: { code: 'DUPLICATE_RECORD' } } })
    await submit()
    expect(root.textContent).toContain('Username or email is already in use')
  })
  it('blocks retries after an uncertain response', async () => {
    await fill()
    fetchMock.mockRejectedValueOnce(new Error('network'))
    await submit()
    expect(root.textContent).toContain('Invitation status is uncertain')
    await submit()
    expect(fetchMock).toHaveBeenCalledTimes(3)
    app.unmount()
    app = Vue.createApp(component)
    app.provide(Vue.ssrContextKey, { modules: new Set() })
    app.component('NuxtLink', { template: '<a><slot /></a>' })
    app.mount(root)
    await Vue.nextTick()
    expect(root.textContent).toContain('Previous invitation status is uncertain')
    expect((root.querySelector('fieldset') as HTMLFieldSetElement).disabled).toBe(true)
  })
})
