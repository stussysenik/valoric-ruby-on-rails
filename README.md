# Valoric Ruby on Rails

Append-only operations replay a Rails workspace back to its current document.

**Reviewed 2026-11-27** · 2026-08-20 → 2026-08-20 · 1 commit

- **What it is** — Rails 8 B2B workspace app with signup, publishing, exports, and live collaboration.
- **Focus** — Reconstructs a shared document from an ordered operation log instead of storing a mutable blob.
- **Learning outcome** — Publish a site, export a target, download its JSONL replay, and co-edit it over WebSocket.
- **Innovation** — ActionCable broadcasts validated operations under a hard seat ceiling; `Operation.replay` folds the ordered log into the document shown to the next joiner.
- **Build** — one-day build, 1 commit

## Screenshots / evidence

No captured visual surface — repo holds only Rails icon assets; `bin/rails --version` fails under system Ruby 2.6.

## Run

```bash
bundle install
bin/rails server
bin/rails test
```
