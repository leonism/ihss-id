<script setup lang="ts">
const session = useAuthSession()
const route = useRoute()
const user = computed(() => session.value?.user)
const unreadNotifications = ref(0)
const canReadNotifications = computed(() => session.value?.permissions?.includes('notification.read') === true)
async function refreshUnreadNotifications() {
  if (!canReadNotifications.value) {
    unreadNotifications.value = 0
    return
  }
  try {
    const response = await $fetch<{ meta: { unread_count: number } }>('/api/v1/notifications', {
      query: { page: 1, page_size: 1 },
      retry: 0,
    })
    unreadNotifications.value = response.meta.unread_count
  } catch {
    // Keep the shell usable when the notification service is unavailable.
  }
}
function handleNotificationsUpdated() {
  refreshUnreadNotifications()
}
watch(() => user.value?.id, refreshUnreadNotifications, { immediate: true })
watch(() => route.fullPath, refreshUnreadNotifications)
onMounted(() => {
  window.addEventListener('ihss:notifications-updated', handleNotificationsUpdated)
  refreshUnreadNotifications()
})
onBeforeUnmount(() => window.removeEventListener('ihss:notifications-updated', handleNotificationsUpdated))
const links = computed(() => {
  const role = user.value?.role_name
  const base = [
    { to: '/dashboard', label: 'Dashboard' },
    { to: '/profile', label: 'Profil Saya / My Profile' },
  ]
  if (role === 'PLATFORM_ADMIN') base.push({ to: '/admin/users', label: 'Pengguna / Users' })
  if (canReadNotifications.value) {
    base.push({ to: '/notifications', label: unreadNotifications.value > 0 ? `Notifikasi / Notifications (${unreadNotifications.value})` : 'Notifikasi / Notifications' })
  }
  if (session.value?.permissions?.includes('reference.read')) {
    base.push({ to: '/reference-data', label: 'Data Referensi / Reference Data' })
  }
  if (session.value?.permissions?.includes('equipment.read')) {
    base.push({ to: '/equipment', label: 'Peralatan / Equipment' })
  }
  if (session.value?.permissions?.includes('distribution.read')) {
    base.push({ to: '/distributions', label: 'Distribusi / Distribution' })
  }
  if (session.value?.permissions?.includes('test.read')) {
    base.push({ to: '/functional-tests', label: 'Uji Fungsi / Functional Tests' })
  }
  if (session.value?.permissions?.includes('training.read')) {
    base.push({ to: '/trainings', label: 'Pelatihan / Training' })
  }
  if (session.value?.permissions?.includes('handover.read')) {
    base.push({ to: '/handovers', label: 'Serah Terima / Handover' })
  }
  if (session.value?.permissions?.includes('ticket.read')) {
    base.push({ to: '/tickets', label: 'Laporan Kendala / Fault Tickets' })
  }
  if (session.value?.permissions?.includes('pm.read')) {
    base.push({ to: '/maintenance', label: 'Pemeliharaan / Maintenance' })
  }
  if (session.value?.permissions?.includes('downtime.read')) {
    base.push({ to: '/downtime', label: 'Downtime' })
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
