// Nitro re-exports named server.ts exports from the deployed Cloudflare Worker
// entrypoint. Keep the default fetch handler empty so Nitro continues to route
// requests through its generated application handler.
export { RateLimitCounter as IHSSRateLimitCounter } from './cloudflare/rate-limiter/src/index'

export default {
  fetch() {},
}
