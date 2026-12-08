<script setup lang="ts">
definePageMeta({ layout: false })

const route = useRoute()
const router = useRouter()
const recoveryToken = ref('')
const recoveryType = ref<'token_hash' | 'code' | ''>('')
const password = ref('')
const confirmation = ref('')
const loading = ref(false)
const ready = ref(false)
const completed = ref(false)
const errorMsg = ref('')

onMounted(async () => {
  const tokenHash = typeof route.query.token_hash === 'string' ? route.query.token_hash : ''
  const code = typeof route.query.code === 'string' ? route.query.code : ''
  if (tokenHash) {
    recoveryToken.value = tokenHash
    recoveryType.value = 'token_hash'
  } else if (code) {
    recoveryToken.value = code
    recoveryType.value = 'code'
  }
  // Remove one-time credentials from the visible URL and browser history.
  await router.replace({ path: '/reset-password' })
  ready.value = Boolean(recoveryToken.value)
})

async function submit() {
  errorMsg.value = ''
  if (!recoveryToken.value || !recoveryType.value) {
    errorMsg.value = 'Tautan pemulihan tidak valid atau sudah kedaluwarsa.'
    return
  }
  if (password.value.length < 8 || password.value.length > 200) {
    errorMsg.value = 'Password harus terdiri dari 8 sampai 200 karakter.'
    return
  }
  if (password.value !== confirmation.value) {
    errorMsg.value = 'Konfirmasi password tidak sama.'
    return
  }

  loading.value = true
  try {
    await $fetch('/api/v1/auth/password/reset', {
      method: 'POST',
      body: {
        [recoveryType.value]: recoveryToken.value,
        password: password.value,
      },
    })
    recoveryToken.value = ''
    password.value = ''
    confirmation.value = ''
    completed.value = true
  } catch (error: any) {
    errorMsg.value = error?.data?.error?.message || 'Tautan pemulihan tidak valid atau sudah kedaluwarsa.'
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
        <h1 class="text-xl font-semibold">Reset Password</h1>
        <p class="text-sm text-muted-foreground">Buat password baru untuk akun Anda.</p>
      </div>
      <p v-if="!ready && !completed" class="text-sm text-muted-foreground" role="status">Memeriksa tautan pemulihan...</p>
      <template v-if="ready && !completed">
        <label class="block space-y-1">
          <span class="text-sm">Password baru</span>
          <input v-model="password" type="password" autocomplete="new-password" minlength="8" maxlength="200" required class="w-full rounded-md border px-3 py-2 text-sm" />
        </label>
        <label class="block space-y-1">
          <span class="text-sm">Konfirmasi password</span>
          <input v-model="confirmation" type="password" autocomplete="new-password" minlength="8" maxlength="200" required class="w-full rounded-md border px-3 py-2 text-sm" />
        </label>
      </template>
      <p v-if="completed" class="text-sm text-green-700" role="status">
        Password berhasil diperbarui. Semua sesi sebelumnya telah dicabut. Silakan masuk kembali.
      </p>
      <p v-if="errorMsg" class="text-sm text-red-600" role="alert">{{ errorMsg }}</p>
      <button v-if="ready && !completed" :disabled="loading" class="w-full rounded-md bg-foreground text-background px-3 py-2 text-sm disabled:opacity-50">
        {{ loading ? 'Memperbarui...' : 'Simpan password baru' }}
      </button>
      <NuxtLink to="/login" class="block text-center text-sm text-muted-foreground underline">Kembali ke login</NuxtLink>
    </form>
  </main>
</template>
