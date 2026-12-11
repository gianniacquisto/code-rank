# Technologies

What a technology is on the site and where its facts come from. Why it is shaped this way is in [ADR 0003](adr/0003-technology-data-sourcing.md).

## The record

| Column | What it holds | Written by |
| --- | --- | --- |
| `name` | required, and unique whatever its case (a validation, and an index on `lower(name)`, see below) | people |
| `slug` | the identity, and the address `/technologies/:slug`. Taken from the first name and kept when it is renamed, numbered from `-2` when taken, `technology-<id>` when the name gives nothing | the app, once |
| `reviewed` | an admin stands behind it. Without it the pages say "unreviewed" | admins |
| `description` | the local description | admins |
| `homepage_url` | optional, any https URL | admins |
| `github_repo` | optional `owner/repo`, unique whatever its case. The GitHub URL is derived from it | admins |
| `github_stars`, `github_description`, `github_archived`, `github_pushed_at`, `github_license`, `github_language`, `github_etag`, `github_fetched_at` | what GitHub said, and when | `GithubSyncJob` only |

New technologies come from [the post editor](#new-from-the-post-editor), `db/seeds.rb` (new databases) or the Rails console. Admins edit and create them in [the admin pages](#admin-pages); the links below come from the seeds and the console only.

When `github_repo` changes, the fetched columns are cleared, so one repository's facts never show under another.

**Rows from before slugs.** The migration that added these columns marked every existing technology reviewed, gave it a slug (oldest first, so the oldest keeps the unnumbered one) and converted `github_url` into `github_repo`. A URL that does not name exactly one repository, or one an older row already holds, left `github_repo` empty. Duplicate names were left as they are: such a row fails validation when its name is saved again. The old `github_url` column and the `stars` table are still in the database and unused; dropping them is a later ticket. Because the `stars` table keeps its foreign keys, a user or technology that still has rows there cannot be deleted until those rows are.

**Unique names.** `index_technologies_on_lower_name` holds one row per name whatever its case (SQLite folds Latin letters only). Its migration runs when production boots, so where two rows already share a name it keeps both, creates no index and logs a line starting `SKIPPED index_technologies_on_lower_name` with the names. The migration counts as run, so after renaming or merging such rows a new migration has to add the index. A database loaded from `db/schema.rb` always has it.

## New from the post editor

When what is typed after `[[` matches no technology, the [menu](posts.md#writing) also offers `Create "<name>" (unreviewed)`. Picking it writes `[[technology:<name>]]` and adds the name to the form as a hidden `post[new_technologies][]` field. Nothing exists yet. Saving the post creates, with `reviewed` off and no repository, those names that were picked and that the body still links:

- A link that was only typed creates nothing, and neither does a picked name whose link was deleted or sits in code.
- A name that already resolves to a technology, in any case, links that one, also one the author [could not see](#who-sees-a-technology).
- At most 3 are created per save, the first 3 in body order, and none with a name over 60 characters. The rest stay plain text, and the choice is not kept after a save: pick Create again.
- A post that does not save creates nothing, and neither does a preview, which shows such a link as plain text. A form that comes back with errors keeps the choices.

The created technology is joined to the post like any [linked one](posts.md#links-to-technologies-and-topics), and stays when the link or the post goes.

## Admin pages

Admins only, under `/admin` (a guest is sent to sign in, a member gets 403).

- `/admin/technologies` lists every technology, listed or not, by name (case ignored). Each row has the name (linking to the public page), the repository, the status (reviewed or unreviewed, plus "not listed" when `Technology.listed` leaves it out) and an Edit link. "New technology" opens the create form. The admin dashboard and the public page of a technology (for admins) link in.
- `/admin/technologies/new` and `/admin/technologies/:slug/edit` share one form: `name`, `description`, `homepage_url`, `github_repo` and `reviewed`. The model's validations apply and failures show with a 422. A save returns to the edit form with a notice. A rename never changes the slug.
- A blank description is stored as none. Changing `github_repo` clears the fetched columns and queues `GithubSyncJob`, as in [the record](#the-record).
- Not editable here: the links between technologies, deleting, merging. These actions write no moderation history.

## Who sees a technology

Anyone signed in can create a technology, so its name is not public until the site has a reason to show it. A technology is **listed** when it is reviewed, or a [publicly visible](posts.md#status-and-who-sees-and-does-what) post links it (the `Technology.listed` scope). A listed one is on every public surface. One that is not listed is on none, and a viewer sees it only when they are an admin, or a post they wrote that is not removed links it (`Technology.visible_to`).

| Surface | A technology that is not listed |
| --- | --- |
| `/technologies`, the sitemap, the [export](export.md), the [MCP server](mcp.md) | left out for everyone, admins included. The export and MCP also leave out the `links` entries that point at it, and MCP answers a lookup as not found |
| `/technologies/:slug` | 404, except for a viewer who may see it |
| Related technologies on another technology's page | the line is left out, except for a viewer who may see it |
| The post form's technology list | offered to a viewer who may see it. The list also keeps what the post has joined |
| Saving or previewing a post with its id | the id is dropped, unless the user may see it or the post has already joined it. Nothing says that it was |
| The `[[` menu | offered to a viewer who may see it |

Publishing a post that links it, or marking it reviewed, lists it. It can stop being listed again: an unreviewed one does when no publicly visible post links it any more, because the post was removed, its author suspended or the join unchecked.

The name still counts as taken. Someone who cannot see it gets the `Create` offer in the `[[` menu, and picking it creates no row: the post joins the existing technology, whatever the case of the name, and its author may see it from then on. A `[[technology:Name]]` link in a post body resolves to it as to any other, for whoever reads that body.

## Links between technologies

`technology_links` holds `from_id`, `to_id` and a `kind`: `based_on` ("Neon is based on PostgreSQL") or `extends`. Both technologies' pages show the sentence.

## Pages

Both are open to everyone, for the technologies they [may see](#who-sees-a-technology). The page of an unreviewed technology, listed or not, asks search engines not to index it (`<meta name="robots" content="noindex">`).

- `/technologies` lists every listed technology, each with its star count and the number of publicly visible posts that link it. It sorts by name, by GitHub stars (those without a count last) or by posts (`?sort=stars`, `?sort=posts`), ties by name.
- `/technologies/:slug` shows the description, or GitHub's labelled "from GitHub, as of <date>" when there is no local one; the homepage; for a technology with a repository, the link and, once fetched, the stars, an "archived on GitHub" badge, the last push, the license and the language with their date; the linked technologies the viewer may see; the topics of the posts that link it; and those posts, newest first publish first.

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
