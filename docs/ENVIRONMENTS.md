# Development environment record

Updated 9 October 2026, Asia/Manila. This is a configuration inventory, not backend acceptance evidence.

## Owner-designated development target

| Field | Record |
| --- | --- |
| Provider | Supabase, selected by the owner for the successor’s development backend. |
| Intended use | Development and fictional integration fixtures; not production or real learner onboarding. |
| Project reference | `wsyzvaukhyclkjtyjezr`, extracted from the owner-supplied dashboard URL. |
| Dashboard | [Open the project](https://supabase.com/dashboard/project/wsyzvaukhyclkjtyjezr) using an authorized Supabase account. |
| Suggested display name | `laro-wika-dev`; actual dashboard name has not been verified. |
| Evidence | Owner supplied the link after preparing the project. The authenticated dashboard could not be inspected through the available web tool. |
| Connection state | Recorded only. No CLI linking, application configuration, credential access or database request has been performed for this target. |

The project reference identifies the intended environment; it is not an API key and does not grant access. No password, API key, service-role key or database connection string is stored here.

## Recommended settings awaiting verification

These were setup recommendations, not observations of the created project:

| Setting | Recommendation | Verification |
| --- | --- | --- |
| Region | Asia-Pacific; Singapore if a specific region is selected. | Actual region unverified. |
| Data API | Enabled for a deliberately exposed API surface. | Unverified. |
| Automatic new-table exposure | Disabled; grant only the privileges each role needs. | Unverified. |
| Automatic RLS | Enabled for new public-schema tables. Define and test policies separately. | Unverified. |
| GitHub deployment integration | Leave unconnected until the migration/deployment workflow is reviewed. | Actual connection state unverified. |

Automatic RLS does not create teacher/student policies or prove access isolation. API grants and row-level policies must both be checked on the effective schema. Project readiness, database contents, authentication configuration, quotas and service health have not been verified.

## Use during this phase

- The HTML proposal continues to use fictional in-memory fixtures and simulated responses. It does not need this database connection.
- Keep the legacy projects and their data independent. Do not copy their credentials or run a combined legacy SQL install into this target.
- Define and version the successor’s schema, migrations, role permissions and stable operation contracts after blueprint review.
- Before the first integration run, verify the actual project identity/settings and confirm it contains only designated disposable fixtures. A name ending in `-dev` alone is not proof of isolation.
- Record credentials in an appropriate local secret store or ignored environment file when integration requires them. Keep privileged secrets out of client code and version control.
- Production is not designated or configured. Provision and verify a separate production environment as part of the later release plan.

## Evidence boundary

This documentation update does not establish successful provisioning, backend readiness, a schema installation, access-policy correctness, live classroom behavior or physical-device acceptance. The active product-review action remains in [STATUS.md](STATUS.md).
