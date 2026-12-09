<script setup lang="ts">
definePageMeta({ layout: false })

const route = useRoute()
const router = useRouter()
const status = ref('Memverifikasi undangan...')
const errorMessage = ref('')
const processing = ref(true)

onMounted(async () => {
  const code = typeof route.query.code === 'string' ? route.query.code : ''
  const tokenHash = typeof route.query.token_hash === 'string' ? route.query.token_hash : ''
  const tokenType = typeof route.query.type === 'string' ? route.query.type : ''

  // Remove one-time proof from the visible URL and browser history before
  // sending it in a same-origin POST body.
  await router.replace('/auth/callback')

  try {
    if (tokenHash && tokenType !== 'invite') {
      throw new Error('Invitation token type is invalid.')
    }
    if (!code && !tokenHash) {
      throw new Error('Invitation proof is missing.')
    }

    await $fetch('/api/v1/auth/invite/accept', {
      method: 'POST',
      body: tokenHash ? { token_hash: tokenHash } : { code },
    })

    const session = await fetchCurrentUser()
    if (!session) throw new Error('The invitation session could not be verified.')

    if (session.is_first_login) {
      await navigateTo('/change-password', { replace: true })
      return
    }
    if (session.user.is_super_admin && session.mfa_required) {
      await navigateTo('/mfa', { replace: true })
      return
    }

    await navigateTo('/dashboard', { replace: true })
  } catch {
    errorMessage.value = 'Undangan tidak dapat diverifikasi atau sudah tidak berlaku. Minta admin memeriksa status akun sebelum mengirim undangan baru.'
    status.value = ''
  } finally {
    processing.value = false
  }
})
</script>

<template>
  <main class="min-h-screen flex items-center justify-center bg-muted/30 p-6">
    <section class="w-full max-w-md space-y-3 rounded-xl border bg-background p-6 text-center shadow-sm">
      <h1 class="text-xl font-semibold">Aktivasi Akun / Account Activation</h1>
      <p v-if="processing" class="text-sm text-muted-foreground" role="status">{{ status }}</p>
      <p v-if="errorMessage" class="text-sm text-red-600" role="alert">{{ errorMessage }}</p>
      <NuxtLink v-if="errorMessage" to="/login" class="inline-flex rounded-md border px-4 py-2 text-sm">Kembali ke Login</NuxtLink>
    </section>
  </main>
</template>
