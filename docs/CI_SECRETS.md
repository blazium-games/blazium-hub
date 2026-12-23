# CI secrets for Blazium Hub

Hub Actions expects these repository secrets (same names as `blazium-cli` where applicable):

| Secret | Purpose |
|--------|---------|
| `DO_ACCESS_KEY` / `DO_SECRET_KEY` | DigitalOcean Spaces upload |
| `DO_SPACE_NAME` / `DO_SPACE_REGION` | Spaces bucket |
| `ES_USERNAME` / `ES_PASSWORD` / `ES_TOTP_SECRET` / `CREDENTIAL_ID` | SSL.com code signing |
| `GPG_PRIVATE_KEY` | Linux artifact detach-sign |
| `CEREBRO_URL` / `BLAZIUM_AUTH` | Cerebro tool registration (if available) |
| `PRODUCTION_ENV` | Multiline file body with `SCRIPT_ENCRYPTION_KEY=` (Hub-only) |

Initial bootstrap uses an ephemeral DigitalOcean App (`secrets-collector-app`) plus the
`export-secrets-to-collector` workflow on `blazium-cli`. Secret **values** are never committed.

## Native release symbols

Create and protect the `production` environment before activating the release workflow. Require trusted branches and release reviewers. Keep the dedicated RSA private key in that environment as `SYMBOL_UNWRAP_KEY`. Set the repository variable `SYMBOL_RECIPIENT_CERT` to the matching PEM public certificate. Use a dedicated encryption pair and keep the code signing key separate.

The build job receives the public certificate. The protected Linux export, Windows signing and installer publication jobs verify the exact native runtime against sealed symbols. The store publisher uses the existing `BLAZIUM_ACCESS_TOKEN` and `BLAZIUM_SECRET_KEY`. For recovery, use `publish-store.yml` and enter the original workflow run ID. A missing signed image or sealed artifact requires a fresh build.
