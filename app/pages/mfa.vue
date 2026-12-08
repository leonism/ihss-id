<script setup lang="ts">
definePageMeta({ layout: false })
const status = ref<any>(null)
const errorMsg = ref('')
onMounted(async () => {
  try { status.value = (await $fetch<any>('/api/v1/auth/mfa/status')).data }
  catch (e: any) { errorMsg.value = e?.data?.statusMessage || 'Gagal memuat status MFA' }
})
</script>
<template>
  <main class="min-h-screen flex items-center justify-center p-6 bg-muted/30">
    <div class="w-full max-w-lg space-y-4 rounded-xl border bg-background p-6 shadow-sm">
      <h1 class="text-xl font-semibold">MFA Diperlukan</h1>
      <p class="text-sm text-muted-foreground">Akun super-admin wajib MFA (AAL2) sebelum akses aplikasi.</p>
      <p v-if="errorMsg" class="text-sm text-red-600">{{ errorMsg }}</p>
      <pre v-if="status" class="text-xs bg-muted p-3 rounded overflow-auto">{{ status }}</pre>
      <p class="text-sm text-muted-foreground">Enrollment/verifikasi TOTP dilanjutkan melalui alur Supabase MFA yang disetujui. Halaman ini adalah gate blokir.</p>
      <button class="rounded-md border px-3 py-2 text-sm" @click="logout()">Keluar</button>
    </div>
  </main>
</template>
