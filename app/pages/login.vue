<script setup lang="ts">
definePageMeta({ layout: false })

const identifier = ref('')
const password = ref('')
const showPassword = ref(false)
const loading = ref(false)
const errorMsg = ref('')

async function submit() {
  errorMsg.value = ''
  loading.value = true
  try {
    const res = await $fetch<any>('/api/v1/auth/login', {
      method: 'POST',
      body: { identifier: identifier.value, password: password.value },
    })
    const data = res?.data
    if (data?.mfa_required) {
      await fetchCurrentUser()
      return navigateTo('/mfa')
    }
    if (data?.user) {
      useAuthSession().value = data
    } else {
      await fetchCurrentUser()
    }
    if (useAuthSession().value?.is_first_login) return navigateTo('/change-password')
    return navigateTo('/dashboard')
  } catch (error: any) {
    errorMsg.value = error?.data?.error?.message || error?.data?.statusMessage || 'Login gagal'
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
        <h1 class="text-xl font-semibold">Masuk</h1>
        <p class="text-sm text-muted-foreground">Gunakan email atau username.</p>
      </div>

      <label class="block space-y-1">
        <span class="text-sm">Email / Username</span>
        <input v-model="identifier" autocomplete="username" required class="w-full rounded-md border px-3 py-2 text-sm" />
      </label>

      <label class="block space-y-1">
        <span class="text-sm">Password</span>
        <div class="flex gap-2">
          <input v-model="password" :type="showPassword ? 'text' : 'password'" autocomplete="current-password" required class="w-full rounded-md border px-3 py-2 text-sm" />
          <button type="button" class="rounded-md border px-3 text-sm" @click="showPassword = !showPassword">
            {{ showPassword ? 'Hide' : 'Show' }}
          </button>
        </div>
      </label>

      <p v-if="errorMsg" class="text-sm text-red-600" role="alert">{{ errorMsg }}</p>
      <button :disabled="loading" class="w-full rounded-md bg-foreground text-background px-3 py-2 text-sm disabled:opacity-50">
        {{ loading ? 'Memproses...' : 'Masuk' }}
      </button>
      <NuxtLink to="/forgot-password" class="block text-center text-sm text-muted-foreground underline">Lupa password?</NuxtLink>
    </form>
  </main>
</template>
