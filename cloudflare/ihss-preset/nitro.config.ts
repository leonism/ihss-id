import type { NitroPreset } from 'nitropack'
import { fileURLToPath } from 'node:url'

export default <NitroPreset>{
  extends: 'cloudflare_module',
  entry: fileURLToPath(new URL('./entry.ts', import.meta.url)),
}
