<script setup lang="ts">
const session = useAuthSession()
const user = computed(() => session.value?.user)
const links = computed(() => {
  const role = user.value?.role_name
  const base = [
    { to: '/dashboard', label: 'Dashboard' },
    { to: '/profile', label: 'Profil Saya / My Profile' },
  ]
  if (role === 'PLATFORM_ADMIN') base.push({ to: '/admin/users', label: 'Pengguna / Users' })
  if (session.value?.permissions?.includes('reference.read')) {
    base.push({ to: '/reference-data', label: 'Data Referensi / Reference Data' })
  }
  if (session.value?.permissions?.includes('equipment.read')) {
    base.push({ to: '/equipment', label: 'Peralatan / Equipment' })
  }
  if (session.value?.permissions?.includes('distribution.read')) {
    base.push({ to: '/distributions', label: 'Distribusi / Distribution' })
  }
  return base
})
</script>
<template>
  <div class="min-h-screen bg-muted/20">
    <header class="border-b bg-background">
      <div class="mx-auto max-w-6xl px-4 py-3 flex items-center justify-between gap-4">
        <div>
          <p class="text-sm font-semibold">IHSS</p>
          <p class="text-xs text-muted-foreground">Authenticated shell</p>
        </div>
        <div class="flex items-center gap-3 text-sm">
          <span v-if="user" class="text-muted-foreground">{{ user.full_name }} ({{ user.role_name }})</span>
          <button class="rounded-md border px-3 py-1.5" @click="logout()">Keluar</button>
        </div>
      </div>
    </header>
    <div class="mx-auto max-w-6xl px-4 py-6 grid gap-6 md:grid-cols-[220px_1fr]">
      <nav class="space-y-1">
        <NuxtLink v-for="l in links" :key="l.to" :to="l.to" class="block rounded-md px-3 py-2 text-sm hover:bg-muted">
          {{ l.label }}
        </NuxtLink>
      </nav>
      <main>
        <slot />
      </main>
    </div>
  </div>
</template>
