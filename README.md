# Laro't Wika

Laro't Wika is a Grade 6 Filipino learning application with a Godot student app and a web-based teacher roster portal. Run application commands from the repository root.

Connected pilot setup and current boundaries: [docs/CONNECTED_PILOT.md](docs/CONNECTED_PILOT.md). Hosted access and physical Android acceptance are still pending.

## Start here

Open **[apps/student-godot/project.godot](apps/student-godot/project.godot)** in Godot 4.7.2.
For the teacher portal, install dependencies with `pnpm install --frozen-lockfile` and follow the [local fixture setup](docs/ACCOUNTS.md).

## Scene gallery

Open the [account-entry gallery](output/scene-gallery/index.html), [Teacher workspace gallery](output/scene-gallery/teacher-workspace/index.html), or [Student workspace gallery](output/scene-gallery/student-workspace/index.html) directly in a browser after generating them.

- Run `pnpm gallery:account-entry` for the teacher and student sign-in and setup flows.
- Run `pnpm gallery:teacher-workspace` for Home, Klase, Aralin, Ulat, and Profile. This command uses Python 3, the installed repository dependencies, bundled Godot, and the adjacent `design/native-scene-studio` fixture.
- Run `pnpm gallery:student-workspace` for Home, Aralin, Laro, Progreso, and Ako. It uses the same local scene studio setup.
- Run `pnpm gallery:website` to capture the [teacher portal website](output/scene-gallery/website/index.html). It uses Chrome and the local fictional account fixture.

The galleries use fictional data. Native workspace galleries group captures by tab and condition and include phone and tablet views. The five main tabs also have desktop views. The website gallery includes phone, tablet, and desktop browser captures for sign-in, classes, roster upload and validation, import recovery, and password handoff and reset. Scene details identify simulated responses and masked passwords.

## Folder guide

| Location | Contents |
| --- | --- |
| [apps/student-godot/](apps/student-godot/) | Godot application: scenes, scripts, runtime assets and public configuration |
| [apps/teacher-web/](apps/teacher-web/) | Teacher roster upload companion |
| [docs/](docs/) | Setup, implementation record and current status |
| [supabase/](supabase/) | Database migration and account service functions |
| [tools/](tools/) | Launch, Android export, fixture and account setup scripts |
| [tests/](tests/) | Account service and browser checks |

## Run from PowerShell

To use the PowerShell launcher, put the Godot Windows console executable in `.tools/godot-4.7.2/` and run these commands from the repository root.

```powershell
# Open the Godot editor
.\tools\run-godot.ps1 -Editor

# Run the Godot app
.\tools\run-godot.ps1
```

See [account setup](docs/ACCOUNTS.md) for the teacher portal and fictional local backend.

## Implementation status

Accounts, native lesson authoring/publication, all eight games, progress, teacher reports and basic class/student lifecycle tools are implemented locally. Eight migrations and three functions are deployed, with hosted/public and native HTTPS boundary checks passing. The starter library's eight Grade 6 drafts await teacher approval. OTP settings, full hosted journeys, website publication and physical Android acceptance remain pending. See [hosted deployment](docs/HOSTED_DEPLOYMENT.md), [implementation](docs/GRADE6_COMPLETION.md) and [current status](docs/STATUS.md).

## Beta security acceptance

Before distributing a beta, follow [the pre-beta security checks](docs/BETA_SECURITY.md) and retain the report from `pnpm security:beta --online`.

