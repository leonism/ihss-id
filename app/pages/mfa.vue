<script setup lang="ts">
definePageMeta({ layout: false })

const status = ref<any>(null)
const enroll = ref<any>(null)
const code = ref('')
const errorMsg = ref('')
const loading = ref(false)

const qrDataUrl = computed(() => {
  const svg = typeof enroll.value?.qr_svg === 'string' ? enroll.value.qr_svg : ''
  if (!svg.startsWith('<svg') || svg.length > 100_000) return ''
  // SVG is rendered as an image resource, never injected into the DOM.
  return `data:image/svg+xml;charset=utf-8,${encodeURIComponent(svg)}`
})

async function loadStatus() {
  errorMsg.value = ''
  try {
    status.value = (await $fetch<any>('/api/v1/auth/mfa/status')).data
  } catch (error: any) {
    errorMsg.value = error?.data?.error?.message || 'Gagal memuat status MFA'
  }
}

async function startEnroll() {
  errorMsg.value = ''
  loading.value = true
  try {
    enroll.value = (await $fetch<any>('/api/v1/auth/mfa/enroll', {
      method: 'POST',
      headers: { 'x-csrf-token': useCookie('ihss_csrf').value || '' },
    })).data
    await loadStatus()
  } catch (error: any) {
    errorMsg.value = error?.data?.error?.message || 'Gagal memulai enrollment MFA'
  } finally {
    loading.value = false
  }
}

async function verify() {
  errorMsg.value = ''
  loading.value = true
  try {
    const factorId = enroll.value?.factor_id
      || status.value?.factors?.totp?.find((factor: any) => factor.status !== 'verified')?.id
    if (!factorId) throw new Error('Factor tidak ditemukan')

    await $fetch('/api/v1/auth/mfa/verify', {
      method: 'POST',
      body: { factor_id: factorId, code: code.value },
      headers: { 'x-csrf-token': useCookie('ihss_csrf').value || '' },
    })

    // Remove enrollment secret and one-time code from reactive memory immediately.
    enroll.value = null
    code.value = ''
    const session = await fetchCurrentUser()
    if (session?.is_first_login) return navigateTo('/change-password')
    return navigateTo('/dashboard')
  } catch (error: any) {
    errorMsg.value = error?.data?.error?.message || error?.message || 'Verifikasi MFA gagal'
  } finally {
    loading.value = false
  }
}

onMounted(loadStatus)
</script>

<template>
  <main class="min-h-screen flex items-center justify-center p-6 bg-muted/30">
    <div class="w-full max-w-lg space-y-4 rounded-xl border bg-background p-6 shadow-sm">
      <h1 class="text-xl font-semibold">MFA Super-Admin</h1>
      <p class="text-sm text-muted-foreground">Akun super-admin wajib MFA (AAL2) sebelum akses aplikasi.</p>
      <p v-if="errorMsg" class="text-sm text-red-600" role="alert">{{ errorMsg }}</p>

      <div v-if="qrDataUrl" class="space-y-2">
        <p class="text-sm font-medium">Scan QR TOTP</p>
        <img :src="qrDataUrl" alt="QR code untuk aplikasi authenticator" class="max-w-56 rounded border bg-white p-2" />
        <p v-if="enroll?.secret" class="text-xs text-muted-foreground break-all">Secret: {{ enroll.secret }}</p>
      </div>

      <div class="flex gap-2">
        <button class="rounded-md border px-3 py-2 text-sm" :disabled="loading" @click="startEnroll">Enroll TOTP</button>
        <button class="rounded-md border px-3 py-2 text-sm" :disabled="loading" @click="loadStatus">Refresh status</button>
      </div>

      <label class="block space-y-1">
        <span class="text-sm">Kode 6 digit</span>
        <input v-model="code" inputmode="numeric" autocomplete="one-time-code" maxlength="6" class="w-full rounded-md border px-3 py-2 text-sm" />
      </label>
      <div class="flex gap-2">
        <button class="rounded-md bg-foreground text-background px-3 py-2 text-sm disabled:opacity-50" :disabled="loading || !/^\d{6}$/.test(code)" @click="verify">Verifikasi</button>
        <button class="rounded-md border px-3 py-2 text-sm" :disabled="loading" @click="logout()">Keluar</button>
      </div>
    </div>
  </main>
</template>
