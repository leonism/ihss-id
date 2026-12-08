export default defineEventHandler(async (event) => {
  const supabase = createSupabaseServerClient(event)
  // Idempotent: ignore signOut errors (already logged out / expired)
  await supabase.auth.signOut().catch(() => {})
  // Clear Supabase cookies visible to this helper by expiring common names is handled by signOut;
  // also clear CSRF cookie? keep CSRF cookie for next login form.
  setResponseStatus(event, 204)
  return null
})
