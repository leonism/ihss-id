import type { NitroPreset } from 'nitropack'
import { fileURLToPath } from 'node:url'

// Keep the Durable Object class in the application Worker module itself.
// This avoids a separate rate-limiter Worker and service binding in both environments.
export default <NitroPreset>{
  extends: 'cloudflare_module',
  entry: fileURLToPath(new URL('./entry.ts', import.meta.url)),
}
