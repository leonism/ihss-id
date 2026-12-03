# Security Policy

## Reporting a Vulnerability

Please do not open public issues for security vulnerabilities.

Report vulnerabilities privately to the maintainers through the repository's private security reporting channel (GitHub Security Advisories, if enabled) or a designated maintainer contact.

Include:

- description of the issue
- affected files/components
- reproduction steps or proof of concept
- impact assessment
- suggested mitigation (if available)

## Security Expectations

- Never commit secrets, tokens, private keys, or production credentials.
- Use Supabase RLS and least-privilege access for data paths.
- Use HTTPS/TLS for all external communication.
- Validate and sanitize untrusted input at trust boundaries.
- Redact PII/secrets from logs, screenshots, and issue reports.
