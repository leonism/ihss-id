<script setup lang="ts">
import type { AuthSession } from '../composables/useAuth'

definePageMeta({ middleware: ['auth'] })

type Profile = {
  id: string
  username: string
  full_name: string
  email: string
  phone: string | null
  role: { id: string; name: string; display_name: string }
  facility_id: string | null
  region_id: string | null
  is_active: boolean
  is_first_login: boolean
  is_super_admin: boolean
  created_at: string
  updated_at: string
}

const session = useAuthSession()
const loading = ref(true)
const saving = ref(false)
const errorMessage = ref('')
const successMessage = ref('')
const profile = ref<Profile | null>(null)
const etag = ref('')
const fullName = ref('')
const phone = ref('')
const initialFullName = ref('')
const initialPhone = ref('')

const isDirty = computed(() => fullName.value !== initialFullName.value || phone.value !== initialPhone.value)

async function loadProfile() {
  loading.value = true
  errorMessage.value = ''
  successMessage.value = ''
  try {
    const response = await $fetch.raw<{ success: boolean; data: Profile }>('/api/v1/users/me')
    profile.value = response._data?.data || null
    etag.value = response.headers.get('etag') || ''
    if (!profile.value || !etag.value) {
      throw new Error('Respons profil tidak lengkap. Muat ulang halaman.')
    }
    fullName.value = profile.value.full_name
    phone.value = profile.value.phone || ''
    initialFullName.value = fullName.value
    initialPhone.value = phone.value
  } catch (error: any) {
    errorMessage.value = error?.data?.error?.message || error?.message || 'Profil tidak dapat dimuat.'
  } finally {
    loading.value = false
  }
}

async function saveProfile() {
  errorMessage.value = ''
  successMessage.value = ''

  const normalizedName = fullName.value.trim()
  const normalizedPhone = phone.value.trim()
  if (!normalizedName || normalizedName.length > 200) {
    errorMessage.value = 'Nama lengkap wajib diisi dan maksimal 200 karakter.'
    return
  }
  if (normalizedPhone && !/^[+0-9().\s-]{6,20}$/.test(normalizedPhone)) {
    errorMessage.value = 'Format nomor telepon tidak valid.'
    return
  }
  if (!etag.value) {
    errorMessage.value = 'Versi profil tidak tersedia. Muat ulang sebelum menyimpan.'
    return
  }

  saving.value = true
  try {
    const response = await $fetch<{ success: boolean; data: Profile }>('/api/v1/users/me', {
      method: 'PATCH',
      body: {
        full_name: normalizedName,
        phone: normalizedPhone || null,
      },
      headers: {
        'If-Match': etag.value,
        'x-csrf-token': useCookie('ihss_csrf').value || '',
      },
    })
    profile.value = response.data
    fullName.value = response.data.full_name
    phone.value = response.data.phone || ''
    initialFullName.value = fullName.value
    initialPhone.value = phone.value
    // The PATCH response ETag is read with raw fetch to preserve the new version.
    const refreshed = await $fetch.raw<{ success: boolean; data: Profile }>('/api/v1/users/me')
    etag.value = refreshed.headers.get('etag') || ''
    profile.value = refreshed._data?.data || response.data
    if (session.value) session.value.user.full_name = response.data.full_name
    successMessage.value = 'Profil berhasil diperbarui.'
  } catch (error: any) {
    if (error?.statusCode === 409 || error?.status === 409) {
      errorMessage.value = 'Profil berubah di sesi lain. Muat ulang data sebelum menyimpan kembali.'
    } else {
      errorMessage.value = error?.data?.error?.message || 'Profil tidak dapat diperbarui.'
    }
  } finally {
    saving.value = false
  }
}

onMounted(loadProfile)
</script>

<template>
  <section class="mx-auto max-w-3xl space-y-6">
    <header class="space-y-1">
      <p class="text-sm text-muted-foreground">Pengaturan akun / Account settings</p>
      <h1 class="text-2xl font-semibold tracking-tight">Profil Saya / My Profile</h1>
      <p class="text-sm text-muted-foreground">Perbarui informasi kontak akun Anda. Role dan cakupan akses dikelola secara terpisah.</p>
    </header>

    <div v-if="loading" class="rounded-xl border bg-background p-6 text-sm text-muted-foreground" role="status">
      Memuat profil...
    </div>

    <div v-else-if="errorMessage && !profile" class="rounded-xl border bg-background p-6 space-y-3">
      <p class="text-sm text-red-600" role="alert">{{ errorMessage }}</p>
      <button class="rounded-md border px-3 py-2 text-sm" type="button" @click="loadProfile">Coba lagi / Retry</button>
    </div>

    <form v-else-if="profile" class="rounded-xl border bg-background p-6 space-y-5" @submit.prevent="saveProfile">
      <div class="grid gap-4 sm:grid-cols-2">
        <div class="space-y-1">
          <label class="text-sm font-medium" for="username">Username</label>
          <input id="username" :value="profile.username" disabled class="w-full rounded-md border bg-muted px-3 py-2 text-sm text-muted-foreground" />
        </div>
        <div class="space-y-1">
          <label class="text-sm font-medium" for="email">Email</label>
          <input id="email" :value="profile.email" disabled class="w-full rounded-md border bg-muted px-3 py-2 text-sm text-muted-foreground" />
          <p class="text-xs text-muted-foreground">Perubahan email memerlukan alur verifikasi identitas tersendiri.</p>
        </div>
        <div class="space-y-1">
          <label class="text-sm font-medium" for="full-name">Nama lengkap / Full name</label>
          <input id="full-name" v-model="fullName" maxlength="200" required autocomplete="name" class="w-full rounded-md border bg-background px-3 py-2 text-sm" />
        </div>
        <div class="space-y-1">
          <label class="text-sm font-medium" for="phone">Nomor telepon / Phone number</label>
          <input id="phone" v-model="phone" maxlength="20" autocomplete="tel" inputmode="tel" placeholder="+62..." class="w-full rounded-md border bg-background px-3 py-2 text-sm" />
        </div>
      </div>

      <div class="rounded-lg bg-muted/50 p-4 text-sm">
        <p class="font-medium">Informasi akses / Access information</p>
        <dl class="mt-2 grid gap-2 sm:grid-cols-2">
          <div><dt class="text-muted-foreground">Role</dt><dd>{{ profile.role.display_name }}</dd></div>
          <div><dt class="text-muted-foreground">Status</dt><dd>{{ profile.is_active ? 'Aktif / Active' : 'Nonaktif / Inactive' }}</dd></div>
          <div><dt class="text-muted-foreground">Facility</dt><dd class="break-all">{{ profile.facility_id || '-' }}</dd></div>
          <div><dt class="text-muted-foreground">Region</dt><dd class="break-all">{{ profile.region_id || '-' }}</dd></div>
        </dl>
      </div>

      <p v-if="errorMessage" class="text-sm text-red-600" role="alert">{{ errorMessage }}</p>
      <p v-if="successMessage" class="text-sm text-green-700" role="status">{{ successMessage }}</p>

      <div class="flex flex-wrap items-center justify-between gap-3 border-t pt-4">
        <button type="button" class="rounded-md border px-3 py-2 text-sm" :disabled="saving || !isDirty" @click="loadProfile">
          Muat ulang / Discard
        </button>
        <button type="submit" class="rounded-md bg-primary px-4 py-2 text-sm font-medium text-primary-foreground disabled:opacity-50" :disabled="saving || !isDirty">
          {{ saving ? 'Menyimpan...' : 'Simpan perubahan / Save changes' }}
        </button>
      </div>
    </form>
  </section>
</template>
