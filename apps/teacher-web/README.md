# Teacher account portal

The portal follows the Godot teacher roster screen and opens from **Klase → Mga mag-aaral → Bulk upload**. The target is `https://larotwika.freedev.app/`. The portal uses the native logo, courtyard art, classroom icon, and Fredoka. The font license is included under `brand/`.

React/TypeScript portal for the student-account milestone. From the repository root:

```powershell
pnpm install --frozen-lockfile
pnpm dev
```

Copy `.env.example` to ignored `.env.local` and configure only the **public** Supabase URL and publishable key for the browser. The teacher uses the same Supabase identity as the native app. After signing in to the web portal, the Supabase session survives reloads and browser restarts in that browser profile. The portal validates the teacher with the account service before showing the workspace. Use **Sign out** to end the browser session, especially on a shared computer.

For local fictional checks, start `pnpm fixture` in another terminal and set `VITE_FIXTURE_MODE=true` for the development server. The fixture switch cannot activate in a production Vite build. Test-only teacher: `teacher@example.test` / `FictionalTeacher!2026`.

Choose or create an owned class, download a template, and upload one CSV, fillable PDF, or Word DOCX roster. Use `username`, `first_name`, and `last_name` for each student. For CSV or Word, replace the fictional sample rows and keep the headers. Keep one unmerged table in Word. For PDF, fill the downloaded form, leave unused rows blank, and save the filled copy from your PDF viewer. The portal reads the template’s form fields. Use CSV for scanned or flattened rosters.

The limit is 100 students and 2 MB. Usernames are unique across the app ignoring case. The preview identifies the destination class and any rows to correct. The browser reads the original file locally and sends only roster rows to the authenticated service.

Imports keep one operation ID through retry and expose recent server-owned imports after reauthentication. Password handoff is consumed by an atomic server operation. If its response is lost, the teacher uses password reset; the original plaintext cannot be retrieved again. The portal never stores passwords in browser storage. Private CSV downloads are deliberate teacher actions and must be handled privately.

Build locally with `pnpm build` → `dist/teacher-web`. The portal generates the blank PDF in the browser because InfinityFree free hosting blocks PDF files. Run `pnpm templates:pdf` to regenerate the standalone inspection copy in `apps/teacher-web/templates/`.

For release, run `tools/package-pilot-portal.ps1` from the repository root. It builds with the verified public key and project URL from Godot, checks the ZIP, and outputs `build/Teacher-Portal-Pilot.zip`. The browser bundle includes the CSV and Word templates and PDF generation and import code. The ZIP also includes `.htaccess`. Follow [the InfinityFree backup and publication procedure](../../docs/CONNECTED_PILOT.md#infinityfree-website-replacement). Verify the three template downloads, the PDF worker, Supabase CORS, and one fictional import per format after publishing.
