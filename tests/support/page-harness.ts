import { afterAll, beforeAll, beforeEach, vi } from 'vitest'
import { createServer, type ViteDevServer } from 'vite'
import vuePlugin from '@vitejs/plugin-vue'
import * as Vue from 'vue'
import { readFileSync } from 'node:fs'
import { parse, compileScript, compileTemplate } from '@vue/compiler-sfc'
import { transform } from 'esbuild'

/**
 * Mounts a Nuxt page in happy-dom without the Nuxt runtime. Auto-imported
 * composables are injected as globals, the SFC template is compiled to a
 * client render function, and NuxtLink is stubbed.
 */
export function createPageHarness(pagePath: string) {
  let server: ViteDevServer
  let component: any
  const apps: Vue.App[] = []

  beforeAll(async () => {
    server = await createServer({ configFile: false, plugins: [vuePlugin()], server: { middlewareMode: true }, appType: 'custom' })
    component = (await server.ssrLoadModule(pagePath)).default
    const descriptor = parse(readFileSync(pagePath.replace(/^\//, ''), 'utf8')).descriptor
    const result = compileTemplate({
      source: descriptor.template!.content,
      filename: pagePath,
      id: `${pagePath}-test`,
      compilerOptions: {
        mode: 'function',
        expressionPlugins: ['typescript'],
        bindingMetadata: compileScript(descriptor, { id: `${pagePath}-test` }).bindings,
      },
    })
    component.render = new Function('Vue', (await transform(result.code, { loader: 'ts' })).code)(Vue)
  })

  afterAll(async () => {
    for (const app of apps) app.unmount()
    await server?.close()
  })

  function mount(props: { session: Vue.Ref<any>; fetch: ReturnType<typeof vi.fn>; route?: Vue.Ref<any>; cookie?: string }) {
    Object.assign(globalThis, {
      ref: Vue.ref,
      reactive: Vue.reactive,
      computed: Vue.computed,
      watch: Vue.watch,
      onMounted: Vue.onMounted,
      onBeforeUnmount: Vue.onBeforeUnmount,
      nextTick: Vue.nextTick,
      useAuthSession: () => props.session,
      useRoute: () => props.route ? props.route.value : { params: {} },
      useCookie: () => ({ value: props.cookie ?? 'csrf-token' }),
      $fetch: props.fetch,
    })
    const root = document.createElement('div')
    document.body.append(root)
    const app = Vue.createApp(component)
    app.provide(Vue.ssrContextKey, { modules: new Set() })
    app.component('NuxtLink', { props: ['to'], template: '<a :href="to"><slot /></a>' })
    app.mount(root)
    apps.push(app)
    return { app, root }
  }

  return { mount }
}

export async function flush() {
  await Vue.nextTick()
  await new Promise(resolve => setTimeout(resolve, 0))
  await Vue.nextTick()
}

export async function setValue(root: HTMLElement, selector: string, value: string) {
  const element = root.querySelector(selector) as HTMLInputElement | HTMLSelectElement | HTMLTextAreaElement
  element.value = value
  element.dispatchEvent(new Event('input', { bubbles: true }))
  element.dispatchEvent(new Event('change', { bubbles: true }))
  await flush()
}

export async function clickText(root: HTMLElement, text: string) {
  const button = [...root.querySelectorAll('button')].find(item => item.textContent?.includes(text))
  if (!button) throw new Error(`button not found: ${text}`)
  button.click()
  await flush()
}

export async function submitForm(root: HTMLElement) {
  root.querySelector('form')!.dispatchEvent(new Event('submit', { bubbles: true, cancelable: true }))
  await flush()
}

export function pagination(page = 1, totalPages = 1, total = 0) {
  return { page, page_size: 25, total, total_pages: totalPages }
}

export function usersResponse(data: unknown[], page = 1, totalPages = 1, total = data.length) {
  return { data, meta: { pagination: pagination(page, totalPages, total) } }
}

export function okResponse<T>(data: T) {
  return { success: true, data }
}
