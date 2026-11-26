# Teacher account portal

29 October pilot: the root portal is restyled with native artwork and Fredoka. Target hosting is `https://larotwika.freedev.app/`; publication is pending. Use `tools/package-pilot-portal.ps1` from the workspace root after configuring the shared public key. See `docs/CONNECTED_PILOT.md` for backup/upload and acceptance steps. Bundled brand assets come from the native project's documented assets; the Fredoka license accompanies the font.

React/TypeScript portal for the student-account milestone. From the repository root:

```powershell
pnpm install --frozen-lockfile
pnpm dev
```

Copy `.env.example` to ignored `.env.local` and configure only the **public** Supabase URL and publishable key for the browser. The teacher uses the same Supabase identity as the native app. Sessions stay in memory and are cleared by reload/sign-out.

For local fictional checks, start `pnpm fixture` in another terminal and set `VITE_FIXTURE_MODE=true` for the development server. The fixture switch cannot activate in a production Vite build. Test-only teacher: `teacher@example.test` / `FictionalTeacher!2026`.

The teacher chooses/creates an owned class, uploads one CSV or DOCX roster, reviews validation, creates accounts, and retrieves temporary passwords once. Student usernames are globally unique ignoring case; original capitalization is displayed. Both templates use `username,first_name,last_name`. DOCX supports one unmerged table, not free-form document inference. Maximum: 100 students and 2 MB. Files are parsed locally; only validated rows are sent to the authenticated service. Upload files are not stored.

Imports keep one operation ID through retry and expose recent server-owned imports after reauthentication. Password handoff is consumed by an atomic server operation. If its response is lost, the teacher uses password reset; the original plaintext cannot be retrieved again. The portal never stores passwords in browser storage. Private CSV downloads are deliberate teacher actions and must be handled privately.

Build: `pnpm build` → `dist/teacher-web`. Deployment is separate. The server-side fixtures, development tools, tests and secret configuration are not included in the portal bundle. See `docs/ACCOUNTS.md` for backend setup.
