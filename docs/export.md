# The export

`GET /export.json` is the whole public dataset as one JSON document, for keeping the writing or moving it off this app. It holds text and metadata, not the [uploaded image files](#uploaded-images) a post may show. It is open to everyone and downloads as `code-rank-export.json`.

```sh
curl -o code-rank-export.json https://code-rank.com/export.json
```

Each post is licensed as its `license` says, today CC BY 4.0. A copy credits it with its `attribution` line.

## What is in it

- **Posts:** the [publicly visible](posts.md#status-and-who-sees-and-does-what) ones only. Drafts, removed posts and the posts of suspended users are left out.
- **Authors:** only those with at least one post in the export.
- **Technologies:** the [listed](technologies.md#who-sees-a-technology) ones: every reviewed technology, whether or not a post names it, and an unreviewed one that a publicly visible post links.
- **Topics:** all of them, reviewed or not, whether or not a post names them.

Nothing else about a user is in it: no email address, avatar, role, suspension, time of accepting the license or sessions. Moderation records are not in it either. A post's body is the author's own markdown, as written, so it holds whatever the author put there.

## Uploaded images

A post's body may hold links to [images uploaded](posts.md#images) to this site, such as `![name](/uploads/<year>/<random>.<ext>)`. The export carries the body unchanged, so these addresses stay site-relative: resolve them against the host the export came from, the one in the post's `url`.

The export does not carry the image files. A copy that should keep showing them has to download each one from the site while it is still served there. Moved elsewhere without them, the links are broken. Adding the files to the export later would be an additive field.

## Layout

The top level has `schema_version` (an integer, now `1`) and four arrays: `authors`, `posts`, `technologies` and `topics`. Every field below is always present; "or null" says which may be empty. Times are UTC in ISO 8601 with microseconds, such as `2026-12-05T04:00:00.000000Z`. Addresses (`url`) name the host the export was requested from.

### `authors[]`

| Field | Type | Meaning |
| --- | --- | --- |
| `id` | integer | what `posts[].author_id` names |
| `name` | string | the name the site shows |
| `accounts` | array | the author's GitHub account: one element, or none |
| `accounts[].provider` | string | `"github"` |
| `accounts[].id` | string | GitHub's numeric user id, which a rename does not change |
| `accounts[].login` | string or null | the GitHub login at the author's last sign-in |
| `accounts[].url` | string or null | `https://github.com/<login>` |

An author who has signed in with more than one GitHub account is listed with the one used at the last sign-in only, which is the one `login` and `url` belong to. The others are not in the export, so it does not connect them. `accounts` is a list so that a later provider can be another element.

### `posts[]`

| Field | Type | Meaning |
| --- | --- | --- |
| `slug` | string | the identity of a post |
| `url` | string | its page |
| `title` | string | |
| `summary` | string or null | |
| `body` | string | markdown source |
| `author_id` | integer | an `authors[].id` |
| `license` | string | an identifier, such as `CC-BY-4.0` |
| `license_url` | string | the license text |
| `attribution` | string | `"<title>" by <author name>, <url>, licensed under CC BY 4.0 (<license_url>)` |
| `technologies` | array of strings | `technologies[].slug` values |
| `topics` | array of strings | `topics[].slug` values |
| `published_at` | string | the first publish |
| `created_at`, `updated_at` | string | |

### `technologies[]`

| Field | Type | Meaning |
| --- | --- | --- |
| `slug` | string | the identity ([ADR 0003](adr/0003-technology-data-sourcing.md)) |
| `url` | string | its page |
| `name` | string or null | |
| `reviewed` | boolean | an admin stands behind it |
| `description` | string or null | the local description |
| `homepage_url` | string or null | |
| `sources` | array | where it is hosted, empty without a repository |
| `links` | array of `{kind, to}` | outbound only: this technology `based_on` or `extends` the one whose slug is `to`. A link to a technology that is not in the export is left out |
| `created_at`, `updated_at` | string | |

A source has `kind` (today only `"github"`), `id` (`owner/repo`) and `url`, then what GitHub said: `stars` (integer), `description`, `archived` (boolean), `pushed_at`, `license`, `language` and `fetched_at`, the time those facts date from. All seven are null until the first fetch, and any of them may be null after it. A later registry is another element of `sources`, so look a source up by its `kind`.

### `topics[]`

| Field | Type | Meaning |
| --- | --- | --- |
| `slug` | string | the identity, which follows the name |
| `url` | string | its page |
| `name` | string | |
| `description` | string or null | |
| `reviewed` | boolean | |
| `parent` | string or null | the parent's slug. A parent is listed before its children |
| `created_at`, `updated_at` | string | |

## Versioning

Fields are added, and never renamed or removed. A change that would break a reader bumps `schema_version`. Ignore fields you do not know.

## Serving

The document is built on each request, so there is no file to go stale. It is sent with `Cache-Control: no-cache, private` and an ETag made from the number of rows and the latest change of what it reads (and the host): a request with `If-None-Match` gets a 304 without the document being built. A change to the layout alone does not change the ETag, so a held copy gets the new fields after the next change to the data.

Signing in does not change the ETag unless it changes the author's login or name, or which GitHub account is listed, so polling does not show when an author signs in.

Each IP address gets 30 requests an hour, 304s included, then 429.

Building it reads every post into memory. Revisit this (a generated file, or pages) when the document reaches several MB.

## The round trip

`test/integration/export_round_trip_test.rb` imports an export into an empty database and checks that posts, technologies (with their sources, fetched facts and links), topics with their parents and the listed author accounts come back. The importer is test code (`test/support/export_importer.rb`); the app has no import.
