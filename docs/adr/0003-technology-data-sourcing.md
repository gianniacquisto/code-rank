# ADR-0003: Technology Data Sourcing

## Status
Accepted

## Context
A Technology is the software itself (PostgreSQL, Vite, pgvector), as defined in `docs/vision.md`. Today the `technologies` table stores a name and a `github_url`, and the 44 seed rows are hand-copied from GitHub. Facts such as stars, description, license and last activity change often, so a hand-copied value goes stale without anyone noticing.

The vision's rule is that live facts are fetched, not copied. COD-41 (stage 1 pages and GitHub stars), COD-44 (the `get_technology` contract) and COD-45 (the JSON export) all build on this decision. Without a written record, each would guess the identity of a technology and how its facts are refreshed. This ADR settles those questions once.

## Decision

### Unit
- A Technology is one piece of software. A product spread over many repositories (Kubernetes) is one Technology, tied to its main repository.
- A concept (such as "message queue") is a Topic, not a Technology.

### Identity
- Code Rank's own `slug` is the identity of a Technology.
- The GitHub repository is an optional attribute, stored as `github_repo` in the form `owner/repo`, unique when present. It replaces `github_url`, and the URL is derived from it.
- No separate sources table exists until a second source exists.

### Contract shape
- `get_technology` (COD-44) and the JSON export (COD-45) show sources as a list: `sources: [{kind: "github", id: "rails/rails", url}]`.
- A later registry source adds an element to that list without changing the contract or `schema_version`.

### Technologies not on GitHub
- Technologies hosted elsewhere (Fossil, GitLab, closed source) are allowed.
- They have a name, a locally written description and an optional `homepage_url`, and no star count.
- Every Technology may carry `homepage_url`.

### Description
- The local `description` is edited by the admin (COD-43).
- When it is blank, the page shows GitHub's description, labelled "from GitHub, as of <date>".

### Facts fetched from GitHub
- One call per Technology, `GET /repos/{owner}/{repo}`, provides: stars, description, archived flag, last push date, license (SPDX id) and primary language.
- Each fact is stored in its own `github_*` column, with one `github_fetched_at` for the set.
- These columns are never edited by hand. Their only writer is the sync job, so each fact has exactly one writer.

### Freshness
- A daily recurring Solid Queue job fetches the facts, using ETags to avoid repeat transfers.
- A fetch also runs immediately when a Technology is created or its `github_repo` changes.
- A failed fetch keeps the previous values and their date. Pages always show the "as of" date, so staleness is visible.

### Who attaches the repository
- In stage 1 the admin sets `github_repo` when reviewing an unreviewed Technology.
- The editor stays name-only (COD-38). An optional repository field at creation belongs to COD-46.

### Mirrors
- Mirror repositories (such as the PostgreSQL and SQLite mirrors on GitHub) are linked, and their stars are shown under the same "from GitHub" label. They get no special handling.

### Other registries
- Registries such as npm, PyPI, crates.io and Docker Hub are out of stage 1. They are tracked in a separate backlog ticket, "Fetch registry sources (npm, PyPI, crates.io, Docker Hub) for technologies" (COD-57).

### Credentials
- The GitHub token lives in Rails encrypted credentials, never in the repository.

### Relation to ADR 0001
- This ADR supersedes ADR 0001's Code Rank star system. Code Rank's own stars are removed (COD-15, COD-41), and GitHub's star count is fetched and shown with its date instead.

## Consequences

### Positive
- Identity stays stable when a repository moves, is renamed or is not on GitHub at all.
- Facts that change are fetched on a schedule and visibly dated, instead of silently wrong.
- Adding a second source later changes no published contract.

### Negative
- A daily job and a GitHub dependency now exist, bound by API rate limits.
- Pages depend on the last successful fetch, so a long GitHub outage shows older dates.
- Technologies without a `github_repo` show no star count.

## Alternatives Considered

### 1. A `technology_sources` table from day one
- **Rejected:** it adds a join for a single source today. The list shape in the contract keeps the door open instead.

### 2. A flat `github` field in the MCP and export contract
- **Rejected:** adding npm later would break the published contract.

### 3. GitHub's description as the only description
- **Rejected:** it is terse and sometimes wrong (for example "Mirror of ...").

### 4. A local-only description
- **Rejected:** new Technologies would stay blank until the admin wrote one.

### 5. Registry sources in stage 1
- **Rejected:** deferred to COD-57 so stage 1 stays small.

### 6. Stars refreshed more often than daily
- **Rejected:** the value changes slowly and the API budget is limited.

### 7. Special handling for mirror repositories
- **Rejected:** a mirror's stars are still accurate for the repository it names.

## Migration
None in this ADR. The schema change (`github_repo`, the `github_*` columns and `homepage_url`) is built by COD-41, and the contract changes by COD-44 and COD-45.
