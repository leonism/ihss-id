<script setup lang="ts">
const session = useAuthSession()
const user = computed(() => session.value?.user)
</script>
<template>
  <div class="space-y-6">
    <div>
      <h1 class="text-2xl font-semibold">Dashboard</h1>
      <p class="text-sm text-muted-foreground">Foundation only. No live business KPI data.</p>
    </div>

    <div class="grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
      <div class="rounded-xl border bg-background p-4">
        <p class="text-sm text-muted-foreground">Identitas</p>
        <p class="font-medium">{{ user?.full_name }}</p>
        <p class="text-sm">{{ user?.role_name }}</p>
      </div>
      <div class="rounded-xl border bg-background p-4">
        <p class="text-sm text-muted-foreground">Scope</p>
        <p class="text-sm">Facility: {{ user?.facility_id || '-' }}</p>
        <p class="text-sm">Region: {{ user?.region_id || '-' }}</p>
      </div>
      <div class="rounded-xl border bg-background p-4">
        <p class="text-sm text-muted-foreground">Status</p>
        <p class="text-sm">Super admin: {{ user?.is_super_admin ? 'Yes' : 'No' }}</p>
        <p class="text-sm">First login: {{ session?.is_first_login ? 'Yes' : 'No' }}</p>
      </div>
    </div>

    <div class="rounded-xl border border-dashed p-6 text-sm text-muted-foreground">
      Modul bisnis (equipment/distribution/ticket/PM) belum diimplementasi. Placeholder ini bukan data KPI.
    </div>
  </div>
</template>
