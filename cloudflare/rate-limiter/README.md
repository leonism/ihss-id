# IHSS authentication rate limiting

The rate-limit implementation is shared by two deployment topologies:

- **Staging:** the Durable Object class is exported by the custom Nitro preset entry (cloudflare/ihss-preset/entry.ts) and bound directly as IHSS_RATE_LIMIT_COUNTER. It runs inside the existing ihss-id-staging Worker. There is no separate staging rate-limiter Worker or service binding.
- **Production:** the application continues to use the existing private ihss-rate-limiter service Worker through IHSS_RATE_LIMITER. Production topology is intentionally unchanged until separately authorized.

## Request contract

The app calls POST /reserve and POST /release against one Durable Object per HMAC-SHA256 rate-limit key. The payload includes only an HMAC-SHA256 key, random reservation token, threshold, and window. The HMAC secret stays in the application Worker and is never shared with the Durable Object. Raw usernames, email addresses, and IP addresses are never sent to or persisted by the rate limiter.

A login reserves both identifier and IP slots before authentication. A failed login leaves the reservations in place until expiry. A successful login releases both reservations. Password-recovery requests deliberately retain their reservations because the policy counts all requests, regardless of account existence.

## Safety

- No public route or user data API is exposed for the rate limiter.
- The application fails closed in staging and production when the expected rate-limit binding is missing or unavailable.
- The Durable Object validates that each internal request is a JSON object with exactly the four expected fields, rejects nulls/primitives/arrays/unknown fields, and accepts only a 64-character lowercase HMAC digest as the key.
- Durable Object SQLite holds only individual reservation tokens and expiry times. Identifiers and IP addresses are not persisted.
- Each object serializes its own synchronous storage operations.
- The configured maximum window is one hour; IHSS uses 15 minutes for login and recovery limits.
- Staging's new embedded namespace is separate from the existing production namespace. No production Worker or Durable Object is modified by the staging change.
