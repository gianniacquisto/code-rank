# Code Rank — Project Context

## What is this?
A Ruby on Rails 8 app for ranking and reviewing open source software. Built in the open to demystify web app development.

## Tech Stack
- **Rails 8.1.4.1** / **Ruby 3.4.13**
- **SQLite3** (separate files for main DB, cache, queue, cable)
- **Hotwire** (Turbo + Stimulus) via Importmap
- **Puma** + **Thruster** (Rust HTTP accelerator)
- **Posts**: markdown rendered with commonmarker, diagrams with a vendored mermaid build, see [docs/posts.md](docs/posts.md)
- **Technologies**: pages with facts fetched daily from GitHub, see [docs/technologies.md](docs/technologies.md)
- **MCP**: a read-only server for AI agents at `POST /mcp`, with full-text search of posts in an SQLite FTS5 table, see [docs/mcp.md](docs/mcp.md)
- **Solid Queue / Solid Cache / Solid Cable** (Basecamp's modern Rails backends)
- **Kamal** for Docker deployment

---

## Production Deployment

### Server
- **IP**: `116.203.97.159` (Hetzner VPS)
- **Domain**: `code-rank.com` (SSL via Let's Encrypt, handled by Kamal proxy)
- **SSH access**: by key, as the user in the `ssh` block of `config/deploy.yml` (root). Which key a machine uses is local setup and is not recorded here. A key loaded in ssh-agent is offered too, so it works even when the file listed under `ssh.keys` is not on that machine.

### Agent access to the server
- Any command an agent runs that connects to the server (`ssh`, or a `bin/kamal` command that connects), reads included, needs the human's go-ahead in chat for that task. Having working access is not a go-ahead.
- Without it, the usual evidence after a merge is a green `deploy` job in the `CI` run on `main` for that commit, whose `bundle exec kamal deploy` step ran rather than being marked skipped. See `### CI/CD` for the skip rule. A manual deploy shows under the `Deploy` workflow instead.
- What that shows: the new container passed the `/up` health check, so the `db:prepare` at boot succeeded. What it does not show: that a particular feature or job works in production. Report that as not verified; do not probe the server.

### Database at deploy
- `kamal deploy` runs no database task (Kamal version as locked in `Gemfile.lock`).
- `bin/docker-entrypoint` runs `./bin/rails db:prepare` at container boot when the container starts the Rails server (see the `CMD` in `Dockerfile`). It covers every database in `config/database.yml`.
- `db:prepare` seeds only a database it creates. Rows production must get later go in a data migration, as the starting topics did ([docs/posts.md](docs/posts.md#the-starting-topics)).
- So the schema on the persistent volume changes at container boot, and a failed prepare stops the boot: the `/up` health check never passes and the deploy fails.

### Architecture
- **Single-server deployment** — no dedicated job worker server
- Solid Queue runs **inside Puma** via `SOLID_QUEUE_IN_PUMA: true`
- SQLite3 files stored in a **persistent Docker volume** (`code-rank-storage:/rails/storage`)
- Uploaded images are plain files on the same volume, under `storage/uploads` (see [docs/posts.md](docs/posts.md#images)); a backup has to include them
- kamal-proxy refuses request bodies over 3 MB (`proxy.buffering` in `config/deploy.yml`); the setting applies at the next deploy
- Kamal proxy (`kamal-proxy:v0.9.2`) handles SSL termination on ports 80/443

### CI/CD
- GitHub Actions on push to `main`: the CI workflow (`ci.yml`) runs Brakeman, Importmap audit, Rubocop and Tests, then its `deploy` job calls `deploy.yml`, which runs `bundle exec kamal deploy`. The job needs all four checks: if any fails, nothing deploys. Pull request runs never deploy
- Manual deploy: `gh workflow run deploy.yml` (or "Run workflow" on Deploy). It does **not** wait for the checks
- Deploy workflow uses `RAILS_MASTER_KEY`, `KAMAL_REGISTRY_PASSWORD`, `SSH_PRIVATE_KEY` from GitHub secrets
- Image published to Docker Hub as `gianniacquisto/code-rank`
- **Deploy queue**: deploys run one at a time and a running one is not cancelled by a newer push. GitHub keeps one pending deploy per queue and the latest to arrive replaces it, so with three quick pushes the middle one is normally dropped
- **Only the head of `main` deploys**: a push run whose commit is no longer the head logs "Skipping deploy" and ends green. So if the newer commit then fails CI, neither deploys until a later push passes. Likewise, if an older commit's CI finishes after the head's deploy is already pending, it replaces that pending deploy and then skips itself: run Deploy manually
- **Deploy lock**: Kamal acquires a deploy lock automatically. Do **not** add `kamal lock release` before `kamal deploy` — it risks concurrent deploys if a previous run is slow.

---

## Kamal Commands (Production)

Agents need the go-ahead described in `### Agent access to the server` before running these against production.

### Logs — the primary debugging tool
```bash
bin/kamal app logs --lines 100    # Last 100 log lines, then exits (RECOMMENDED)
bin/kamal logs                    # Streams live logs (hangs: Ctrl+C to stop)
```

**Important**: `bin/kamal logs` is an alias for `app logs -f` (see `config/deploy.yml`), and extra arguments are appended to it, so it follows and hangs even with `--lines N`. For scripted/agent use, call `bin/kamal app logs --lines N`.

### Other useful commands
```bash
bin/kamal console                 # Rails console on the server
bin/kamal shell                   # Bash shell on the server
bin/kamal logs -f                 # Live stream (interactive only)
bin/kamal deploy                  # Deploy from local to production
```

### Container naming
Kamal names containers with the commit digest: `code-rank-web-<sha>`.
Each `kamal deploy` keeps the 5 most recent stopped containers (shown as `Exited`) and removes older ones, so there is normally nothing to clean up by hand.

### Making an admin
Admin is the `role` column, and nothing in the app sets it. The person signs in on code-rank.com with GitHub once, then:

```bash
bin/kamal app exec --reuse 'bin/rails "users:promote[github_username]"'
```

The task refuses when no user, or more than one, has that username. An admin sees an "Admin" link in the nav (`/admin`), described in [docs/posts.md](docs/posts.md#moderation).

### Secrets
Defined in `.kamal/secrets` (tracked in git, so references only, never raw values; the Deploy workflow overwrites it on the runner). Locally it reads:
- `config/master.key` (RAILS_MASTER_KEY)
- `KAMAL_REGISTRY_PASSWORD` (Docker Hub token, from the environment)

The id and secret of the production GitHub OAuth app, which sign-in uses, are not in `.kamal/secrets`: they live in `config/credentials.yml.enc`, under `github: { client_id:, client_secret: }`, and `config/master.key` decrypts them.

An optional GitHub API token for the daily fetch of technology facts goes in the same file, under `github: { api_token: }`, see [docs/technologies.md](docs/technologies.md#facts-from-github).

---

## Design

The site is dark only, in the Terminal direction chosen on the design canvas (https://claude.ai/artifact/VxdgnGBZcqFjdhrYGfXrKJ, artboards Terminal and PostSans), which is the reference for the look.

- **Tokens** are custom properties on `:root` at the top of `app/assets/stylesheets/application.css`: `--bg`, `--surface`, `--line`, `--text`, `--text-soft`, `--text-dim`, `--accent`, `--danger`, `--input-border`, the fonts `--font-mono` and `--font-body`, a spacing scale, `--measure` (reading column) and `--page` (page width). Every rule reads a token; a raw colour outside `:root` is a bug. A new text and background pair is checked at 4.5:1 (3:1 from 24px).
- **Fonts** are self-hosted in `app/assets/fonts/`: JetBrains Mono (400, 700) for the frame and IBM Plex Sans (400, 600, 400 italic) for post bodies. Each family keeps its `OFL.txt` beside it, and the licences page (`/license`) credits both. The CSP allows `font-src :self` only; nothing loads from a third party.
- **Frame**: header, footer, flash lines, buttons (`.button`, `.button-secondary`; `.nav-button` is an alias until the forms are renamed) and form fields (`.form-input`, `.error-messages`) live in the same stylesheet. One focus style (`:focus-visible`, a 2px `--accent` outline) covers every focusable element.
- **Lists** (home, posts, topics, technologies) share a few shapes: a shell prompt line (`.prompt`, `aria-hidden`, never a heading's only text; headings it stands for are `.sr-only`), the post list rows with technology tags drawn as `[name]` links by CSS, the topics tree as nested lists (a `<pre>` would read as one block), and the technologies as rows with a `--sort=` link row marked by `aria-current`. The header's `./mcp` link goes to `#connect-your-agent` on the home page.
- **Post page**: a monospace frame (path line, title, summary, meta line with `[topic]` and `[technology]` links, banner as a bordered `.post-status`) around a `.post-body` in IBM Plex Sans at 18px, its headings in JetBrains Mono with a CSS-drawn `##` marker. Diagrams use mermaid's dark theme. Its rules are the Posts section of `application.css`.

## Known Issues / Gaps
- No dedicated job worker server configured (commented out in `deploy.yml`)
- Recurring Solid Queue jobs: one every hour clears finished jobs, and `GithubSyncJob` runs daily (normal, healthy)
- Constant scanner noise: `/wp-admin/install.php` probes from various IPs (normal for any public server)

---

## Operational Notes

### Deploy lock troubleshooting
Kamal uses a directory-based lock (`.kamal/lock-code-rank/`). Newer pushes do not cancel a running deploy, but if a deploy is cancelled by hand or the runner dies mid-deploy, the lock is left behind and blocks subsequent deploys. This is intentional — it prevents two deploys from running concurrently on the same server.

**To clear a stuck lock:**
```bash
ssh root@116.203.97.159 'rm -rf .kamal/lock-code-rank'
```

**Why we don't auto-release the lock:** Adding `kamal lock release` before `kamal deploy` risks concurrent deploys if a previous run is still in progress. A stuck lock is rare and easy to clear; concurrent deploys are dangerous.

- **kamal-proxy version**: Kamal 2.12.0 (the version in `Gemfile.lock`, used by CI and `bin/kamal`) requires kamal-proxy ≥ v0.9.2. If upgrading Kamal, update the proxy on the server first: set `.kamal/proxy/image_version` to the desired version, then `docker stop kamal-proxy && docker rm kamal-proxy` on the server, then `bin/kamal proxy boot`.
