export default defineEventHandler(async (event) => {
  const supabase = createSupabaseServerClient(event)
  await supabase.auth.signOut()
  return { success: true, meta: { request_id: crypto.randomUUID(), timestamp: new Date().toISOString() } }
})
