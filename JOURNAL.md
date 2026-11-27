# JOURNAL.md

Append-only change record.

## 2026-11-27 — portfolio README

- Replaced the Rails generator boilerplate with a portfolio showcase built on the operation log and replay seam; added standard bundle/server/test commands.
- Evidence: Gemfile, `config/routes.rb`, `app/models/operation.rb`, and `app/channels/collaboration_channel.rb`; no capture exists and `bin/rails --version` fails under system Ruby 2.6.
