import '#nitro-internal-pollyfills'
import cloudflareModule from 'nitropack/presets/cloudflare/runtime/cloudflare-module'

// Nitro 2.x does not expose arbitrary Durable Object exports from its generated
// entry. This custom entry extends the standard Cloudflare module and adds the
// rate-limit class to the actual Worker module exports.
export { RateLimitCounter as IHSSRateLimitCounter } from '../rate-limiter/src/index'

export default cloudflareModule
