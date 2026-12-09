import { readFileSync } from 'node:fs'
import { compileScript, parse } from '@vue/compiler-sfc'
import { compile, computed, createApp, defineComponent, nextTick, onMounted, ref } from 'vue'
import ts from 'typescript'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { formatDateTime } from '../app/utils/admin-users'

const source = readFileSync(`${process.cwd()}/app/pages/admin/users/reconciliations.vue`, 'utf8')
const { descriptor } = parse(source)
const script = compileScript(descriptor, { id: 'reconciliations' }).content.replace(/^import .*$/gm, '').replace('export default', 'return')
const javascript = ts.transpileModule(script, { compilerOptions: { target: ts.ScriptTarget.ES2022 } }).outputText
const render = compile(descriptor.template!.content)
const apps: ReturnType<typeof createApp>[] = []

function mount(fetch: ReturnType<typeof vi.fn>, role = 'PLATFORM_ADMIN') {
  const session = ref({ user: { role_name: role }, permissions: role === 'PLATFORM_ADMIN' ? ['user.create'] : [] })
  const component = new Function('_defineComponent', 'ref', 'computed', 'onMounted', 'useAuthSession', '$fetch', 'formatDateTime', javascript)(
    defineComponent, ref, computed, onMounted, () => session, fetch, formatDateTime,
  )
  const setup = component.setup
  component.setup = (props: unknown, context: unknown) => {
    const result = setup(props, context)
    return { ...result }
  }
  component.render = render
  const element = document.createElement('div')
  document.body.appendChild(element)
  const app = createApp(component)
  app.component('NuxtLink', { template: '<a><slot /></a>' })
  app.mount(element)
  apps.push(app)
  return element
}

async function settle() {
  await Promise.resolve()
  await nextTick()
}

afterEach(() => {
  apps.splice(0).forEach(app => app.unmount())
  document.body.innerHTML = ''
})

describe('provisioning reconciliation view', () => {
  it('shows initial loading, then empty state', async () => {
    let resolve!: (value: unknown) => void
    const fetch = vi.fn(() => new Promise(r => { resolve = r }))
    const element = mount(fetch)
    expect(element.textContent).toContain('Loading reconciliations')
    expect(element.textContent).not.toContain('No reconciliations need attention')
    resolve({ data: [] })
    await settle()
    expect(element.textContent).toContain('No reconciliations need attention')
    expect(fetch).toHaveBeenCalledWith('/api/v1/users/provisioning-reconciliations')
  })

  it('keeps rows during refresh and errors without exposing internal IDs', async () => {
    let reject!: (reason: unknown) => void
    const fetch = vi.fn().mockResolvedValueOnce({ data: [{ id: 'internal-operation-id', auth_user_id: 'internal-auth-id', username: 'alice', email: 'alice@example.com', state: 'AUTH_INVITED', failure_code: null, created_at: 'yesterday', updated_at: 'today' }] })
      .mockImplementationOnce(() => new Promise((_resolve, r) => { reject = r }))
    const element = mount(fetch)
    await settle()
    expect(element.textContent).toContain('alice@example.com')
    expect(element.textContent).not.toContain('internal-operation-id')
    expect(element.textContent).not.toContain('internal-auth-id')
    expect(element.textContent).toContain('Follow up manually')
    element.querySelector('button')!.click()
    await nextTick()
    expect(element.textContent).toContain('alice@example.com')
    expect(element.textContent).toContain('Loading reconciliations')
    reject(new Error('offline'))
    await settle()
    expect(element.textContent).toContain('alice@example.com')
    expect(element.querySelector('[role="alert"]')?.textContent).toContain('Unable to load')
  })

  it('blocks non-admins and clears rows on forbidden refresh', async () => {
    const forbiddenFetch = vi.fn()
    expect(mount(forbiddenFetch, 'FIELD_ENGINEER').textContent).toContain('You do not have access')
    expect(forbiddenFetch).not.toHaveBeenCalled()
    const fetch = vi.fn().mockResolvedValueOnce({ data: [{ id: '1', username: 'alice', email: 'alice@example.com', state: 'AUTH_INVITED' }] }).mockRejectedValueOnce({ statusCode: 403 })
    const element = mount(fetch)
    await settle()
    element.querySelector('button')!.click()
    await settle()
    expect(element.textContent).toContain('You do not have access')
    expect(element.textContent).not.toContain('alice@example.com')
  })
})
