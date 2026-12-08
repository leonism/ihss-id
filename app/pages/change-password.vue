<script setup lang="ts">
definePageMeta({ layout: false })
const password = ref('')
const confirm = ref('')
const loading = ref(false)
const errorMsg = ref('')

async function submit() {
  errorMsg.value = ''
  if (password.value !== confirm.value) { errorMsg.value = 'Password tidak sama'; return }
  loading.value = true
  try {
    await $fetch('/api/v1/auth/change-password', { method: 'POST', body: { newPassword: password.value } })
    const u = useAuthUser(); if (u.value) u.value.isFirstLogin = false
    await navigateTo('/dashboard')
  } catch (e: any) {
    errorMsg.value = e?.data?.statusMessage || 'Gagal memperbarui password'
  } finally { loading.value = false }
}
</script>
<template>
  <main class="min-h-screen flex items-center justify-center p-6 bg-muted/30">
    <form class="w-full max-w-sm space-y-4 rounded-xl border bg-background p-6 shadow-sm" @submit.prevent="submit">
      <h1 class="text-xl font-semibold">Ganti Password</h1>
      <p class="text-sm text-muted-foreground">Wajib diganti sebelum melanjutkan.</p>
      <label class="block space-y-1"><span class="text-sm">Password baru</span>
        <input v-model="password" type="password" required minlength="8" class="w-full rounded-md border px-3 py-2 text-sm" />
      </label>
      <label class="block space-y-1"><span class="text-sm">Konfirmasi password</span>
        <input v-model="confirm" type="password" required minlength="8" class="w-full rounded-md border px-3 py-2 text-sm" />
      </label>
      <p v-if="errorMsg" class="text-sm text-red-600" role="alert">{{ errorMsg }}</p>
      <button :disabled="loading" class="w-full rounded-md bg-foreground text-background px-3 py-2 text-sm disabled:opacity-50">
        {{ loading ? 'Menyimpan...' : 'Simpan password' }}
      </button>
    </form>
  </main>
</template>
