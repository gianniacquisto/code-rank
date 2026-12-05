# Technologies

What a technology is on the site and where its facts come from. Why it is shaped this way is in [ADR 0003](adr/0003-technology-data-sourcing.md).

## The record

| Column | What it holds | Written by |
| --- | --- | --- |
| `name` | required, and unique whatever its case (a validation only, see below) | people |
| `slug` | the identity, and the address `/technologies/:slug`. Taken from the first name and kept when it is renamed, numbered from `-2` when taken, `technology-<id>` when the name gives nothing | the app, once |
| `reviewed` | an admin stands behind it. Without it the pages say "unreviewed" | admins |
| `description` | the local description | admins |
| `homepage_url` | optional, any https URL | admins |
| `github_repo` | optional `owner/repo`, unique whatever its case. The GitHub URL is derived from it | admins |
| `github_stars`, `github_description`, `github_archived`, `github_pushed_at`, `github_license`, `github_language`, `github_etag`, `github_fetched_at` | what GitHub said, and when | `GithubSyncJob` only |

Nothing in the app creates or edits a technology yet: new ones will arrive through the post editor and the admin pages. Until then they come from `db/seeds.rb` (new databases) or the Rails console, and the same goes for the links below.

When `github_repo` changes, the fetched columns are cleared, so one repository's facts never show under another.

**Rows from before slugs.** The migration that added these columns marked every existing technology reviewed, gave it a slug (oldest first, so the oldest keeps the unnumbered one) and converted `github_url` into `github_repo`. A URL that does not name exactly one repository, or one an older row already holds, left `github_repo` empty. Duplicate names were left as they are, so the database has no unique index on `name` yet: such a row fails validation when its name is saved again. The old `github_url` column and the `stars` table are still in the database and unused; dropping them is a later ticket. Because the `stars` table keeps its foreign keys, a user or technology that still has rows there cannot be deleted until those rows are.

## Links between technologies

`technology_links` holds `from_id`, `to_id` and a `kind`: `based_on` ("Neon is based on PostgreSQL") or `extends`. Both technologies' pages show the sentence.

## Pages

Both are open to everyone.

- `/technologies`, which is also the home page, lists every technology with its star count and the number of publicly visible posts that link it. It sorts by name, by GitHub stars (those without a count last) or by posts (`?sort=stars`, `?sort=posts`), ties by name.
- `/technologies/:slug` shows the description, or GitHub's labelled "from GitHub, as of <date>" when there is no local one; the homepage; for a technology with a repository, the link and, once fetched, the stars, an "archived on GitHub" badge, the last push, the license and the language with their date; the linked technologies; the topics of the posts that link it; and those posts, newest first publish first.

Posts and the counts and topics taken from them follow the [publicly visible](posts.md#status-and-who-sees-and-does-what) rule.

## Facts from GitHub

`GithubSyncJob` calls `GET /repos/{owner}/{repo}` on `api.github.com`:

- **When:** right after a technology is created with a repository or its `github_repo` changes, and every day at 4am (UTC on the server) for all of them, from `config/recurring.yml`, which only production runs. The daily run starts with the one fetched longest ago.
- **200:** all fetched columns are written. A license GitHub cannot name (`NOASSERTION`) is stored as none.
- **304:** the stored ETag is sent, and an unchanged repository only moves `github_fetched_at`.
- **Failure** (an error status, no network, a body that is not a repository): the previous values and date stay, and a warning is logged. The date on the page is how staleness shows.
- **Rate limit** (429, or 403 with no requests left or a `Retry-After`): logged with the reset time, and the run stops. The next daily run starts with what was left.
- **A moved repository:** redirects are followed, within `api.github.com` only. `github_repo` is not rewritten.

**Token.** Optional, in the encrypted credentials of the environment (`config/credentials.yml.enc` in production):

```yaml
github:
  api_token: ...
```

It needs no permission beyond reading public repositories. Without it the job runs unauthenticated, where GitHub allows 60 requests an hour per address and a 304 counts too. A daily run covers about 60 technologies; with more, the rest wait for a later day.

No test calls GitHub: jobs are only queued in the test environment, and the job's tests answer the HTTP calls themselves.
