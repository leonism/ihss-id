<script setup lang="ts">
const user = useAuthUser()
if (user.value) await navigateTo('/dashboard')
else await navigateTo('/login')
</script>
<template><div /></template>
