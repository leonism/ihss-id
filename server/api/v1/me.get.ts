export default defineEventHandler(async (event) => {
  const identity = await requireIdentity(event, { allowMfaPending: true })
  return {
    success: true,
    data: { user: identity },
    meta: { request_id: crypto.randomUUID(), timestamp: new Date().toISOString() },
  }
})
