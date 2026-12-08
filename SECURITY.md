# Security Policy

Adversarial Review is a prototype. Only the `main` branch is supported.

## Reporting a vulnerability

Please report privately through GitHub:
https://github.com/technotenshi/adversarial-review/security/advisories/new

Do not open a public issue for a vulnerability. Include what you found, how to reproduce it, and the commit you tested. This is a personal project, so there is no response time guarantee; reports are read and answered as time allows.

## Scope

The tool runs AI agents against a target project, and its synthesis phase edits that project with permissions skipped. Reports about that behavior, about secrets leaking into artifacts, or about the repository's own scripts are in scope. Problems in the Claude or Codex command line tools belong with their vendors.
