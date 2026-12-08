<script setup lang="ts">
definePageMeta({ layout: false })

const identifier = ref('')
const loading = ref(false)
const accepted = ref(false)
const errorMsg = ref('')

async function submit() {
  errorMsg.value = ''
  accepted.value = false
  loading.value = true
  try {
    await $fetch('/api/v1/auth/password/forgot', {
      method: 'POST',
      body: { identifier: identifier.value },
    })
    accepted.value = true
  } catch (error: any) {
    errorMsg.value = error?.data?.error?.message || 'Permintaan belum dapat diproses. Silakan coba lagi.'
  } finally {
    loading.value = false
  }
}
</script>

<template>
  <main class="min-h-screen flex items-center justify-center p-6 bg-muted/30">
    <form class="w-full max-w-sm space-y-4 rounded-xl border bg-background p-6 shadow-sm" @submit.prevent="submit">
      <div class="space-y-1">
        <p class="text-sm font-medium text-muted-foreground">IHSS</p>
        <h1 class="text-xl font-semibold">Lupa Password</h1>
        <p class="text-sm text-muted-foreground">Masukkan email atau username yang terdaftar.</p>
      </div>
      <label class="block space-y-1">
        <span class="text-sm">Email / Username</span>
        <input v-model="identifier" autocomplete="username" required maxlength="100" class="w-full rounded-md border px-3 py-2 text-sm" />
      </label>
      <p v-if="accepted" class="text-sm text-green-700" role="status">
        Apabila akun tersebut terdaftar, instruksi pemulihan akan dikirim ke alamat email yang terkait.
      </p>
      <p v-if="errorMsg" class="text-sm text-red-600" role="alert">{{ errorMsg }}</p>
      <button :disabled="loading" class="w-full rounded-md bg-foreground text-background px-3 py-2 text-sm disabled:opacity-50">
        {{ loading ? 'Memproses...' : 'Kirim instruksi pemulihan' }}
      </button>
      <NuxtLink to="/login" class="block text-center text-sm text-muted-foreground underline">Kembali ke login</NuxtLink>
    </form>
  </main>
</template>
