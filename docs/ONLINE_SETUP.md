# Online setup handoff

Target: `wsyzvaukhyclkjtyjezr`. Authenticated preflight, all eight migrations, all three functions and the public/native HTTPS boundaries are now verified. See [HOSTED_DEPLOYMENT.md](HOSTED_DEPLOYMENT.md) for authoritative current results. Email delivery to the user's controlled inbox is confirmed, but its link-only template still needs the required code settings. Deployed-browser, complete account/learning and device acceptance remain pending.

## Private access file

Fill `.local/deployment.env` on this computer. It is ignored and must never be uploaded or pasted into chat. It contains no working credentials initially. Use the Supabase plugin when its authenticated tools are available; a personal access token/database password is the CLI fallback, not a requirement to send credentials through chat.

- Supabase: project Settings → API Keys provides the public publishable key and server secret. Account → Access Tokens provides the CLI token. The database password is the project's database credential, not the Supabase account password.
- Your existing SMTP provider: copy its SMTP host, port, username, password and verified sender address. Do not use an ordinary mailbox password unless the provider explicitly documents that method.
- InfinityFree: the control panel's FTP Details provides host and FTP username. Use that hosting account's FTP password and exact website document root. Do not guess or replace an unrelated site's root.

The file itself makes no remote changes. Built-in server credentials and Vault now supply the hosted runtime, so copying server keys into this file is unnecessary. A management token is optional for Auth configuration automation. The user chose manual Auth settings; preserve current Google/SMTP values unless a verified provider change is needed. Do not fill a field you cannot identify.

## Deployment sequence

1. Authenticate to the designated project. Run `tools/hosted-preflight.sql`, inspect migration history and grants, and privately review any existing records. Stop on real learner/production data or incompatible `lw_*` objects. Record a redacted preflight decision before writes.
2. The **eight** source migrations are already deployed and history matches the source versions. The latest is `20261030100708_hosted_runtime_bootstrap.sql`. Preserve historical files and existing rows; use a dry-run before future changes.
3. The stable roster secret is already generated in encrypted Vault and must not be rotated during pending handoffs. The three functions already use built-in key dictionaries and the service-only Vault reader. Explicit environment overrides remain supported for separately managed deployments. Exact portal-origin CORS and handler authorization are deployed.
4. In Auth settings, configure the existing SMTP provider, verified sender, teacher email confirmation/recovery templates, 12-character minimum passwords, eight-digit codes, 600-second expiry and 60-second resend interval. Configure `https://larotwika.freedev.app/` as the site URL. Test actual mail delivery; saving settings is not email acceptance.
5. Write only the verified public URL/key into native `config/public.cfg` and the portal's ignored `.env.local`. Never copy the server secret or access token into Vite or Godot configuration.
6. Build `tools/package-pilot-portal.ps1` without `-AllowUnconfigured`. Download a private backup of the entire existing website root, including hidden files. Upload only the reviewed build contents, including `.htaccess`. Preserve unrelated files. Verify HTTPS, root assets, fonts, CSV/DOCX templates and the actual deployed portal journeys; fix any proxy redirect loop.
7. Register two fictional acceptance teachers using controlled inboxes. Fill ignored `.local/hosted.env`, explicitly confirm the reviewed development preflight, then run `pnpm test:hosted`. The runner includes all eight modes, immutable retries, class lifecycle, ownership, CORS and reset/session checks. It does not establish inbox, deployed-browser or Android acceptance.
8. Export the connected APK without the diagnostic override. On a real Android phone/tablet, complete the documented network/lifecycle/keyboard/speech journey. Record signature/hash and separate acceptance evidence.

The schema/functions are deployed and a signup test was sent to the controlled Gmail inbox. No website replacement or SMTP/Auth settings change has been performed. Current acceptance remains exactly as recorded in HOSTED_DEPLOYMENT.md.

Official references: [Supabase API keys](https://supabase.com/docs/guides/getting-started/api-keys), [SMTP settings](https://supabase.com/docs/guides/auth/auth-smtp), [Management API](https://supabase.com/docs/reference/api/introduction).
