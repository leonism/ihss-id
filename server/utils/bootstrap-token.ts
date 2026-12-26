export function constantTimeTokenMatch(expected: string, supplied: string): boolean {
  const encoder = new TextEncoder()
  const a = encoder.encode(expected)
  const b = encoder.encode(supplied)
  let difference = a.length ^ b.length
  const length = Math.max(a.length, b.length)
  for (let index = 0; index < length; index += 1) {
    difference |= (a[index] || 0) ^ (b[index] || 0)
  }
  return difference === 0 && a.length > 0
}
