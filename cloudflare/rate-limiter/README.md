# IHSS authentication rate-limit Worker

This Worker is a private service used by the IHSS application. It uses one Durable Object per HMAC-SHA256 rate-limit key and SQLite-backed reservations to serialize attempts for that key.

## Required deployment

Deploy this directory as the Worker service named `ihss-rate-limiter` with a Durable Object namespace binding named `LIMITERS` targeting the exported `RateLimitCounter` class. Apply the initial SQLite class migration when deploying the Worker.

Bind the application Worker to this service using the service-binding name:

`IHSS_RATE_LIMITER`

The application must not be treated as production-ready until this service is deployed, its Durable Object migration is applied, the application service binding is verified, and the application Worker has a unique `IHSS_RATE_LIMIT_HMAC_SECRET` secret of at least 32 random characters.

## Request contract

The application calls `POST /reserve` and `POST /release` through the private service binding. The payload includes only an HMAC-SHA256 key, random reservation token, threshold, and window. The HMAC secret stays in the application Worker and is not shared with the rate-limit Worker. Raw usernames, email addresses, and IP addresses are never sent to or persisted by this Worker.

A login reserves both identifier and IP slots before authentication. A failed login leaves the reservations in place until expiry. A successful login releases both reservations. Password-recovery requests deliberately retain their reservations because the policy counts all requests, regardless of account existence.

## Safety

- No public route or user data API is exposed by the application for this service.
- The application fails closed in production when the service binding is missing or unavailable. The Worker validates that each internal request is a JSON object with exactly the four expected fields, rejects nulls/primitives/arrays/unknown fields, and accepts only a 64-character lowercase HMAC digest as the key.
- Durable Object SQLite holds only hashed keys' individual reservation tokens and expiry times.
- Each object serializes its own synchronous storage operations.
- The configured maximum window is one hour; IHSS uses 15 minutes for login and recovery limits.
- This Worker has not been deployed or bound to the production application as part of this repository change.
