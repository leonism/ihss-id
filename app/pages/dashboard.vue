<script setup lang="ts">
const user = useAuthUser()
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
        <p class="font-medium">{{ user?.fullName }}</p>
        <p class="text-sm">{{ user?.roleName }}</p>
      </div>
      <div class="rounded-xl border bg-background p-4">
        <p class="text-sm text-muted-foreground">Scope</p>
        <p class="text-sm">Facility: {{ user?.facilityId || '-' }}</p>
        <p class="text-sm">Region: {{ user?.regionId || '-' }}</p>
      </div>
      <div class="rounded-xl border bg-background p-4">
        <p class="text-sm text-muted-foreground">Status</p>
        <p class="text-sm">Super admin: {{ user?.isSuperAdmin ? 'Yes' : 'No' }}</p>
        <p class="text-sm">First login: {{ user?.isFirstLogin ? 'Yes' : 'No' }}</p>
      </div>
    </div>

    <div class="rounded-xl border border-dashed p-6 text-sm text-muted-foreground">
      Modul bisnis (equipment/distribution/ticket/PM) belum diimplementasi. Placeholder ini bukan data KPI.
    </div>
  </div>
</template>
