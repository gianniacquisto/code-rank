# ADR-0004: Sitemap rendered on request

## Status
Accepted. Supersedes [ADR 0002](0002-sitemap-and-seo.md) on the gem, regeneration, generated files, host and technology entries.

## Context
ADR 0002 generated `public/sitemap/sitemap.xml` with the `sitemap_generator` gem from a daily job. The file never existed in production:

- The job failed every night and nothing alerted anyone.
- `public/` is owned by `root` in the container, so the `rails` user cannot write to it.
- `public/` is not on the persistent volume, so every deploy would wipe the file.
- Files in `public/` are served with a one-year `cache-control` header.

## Decision
`SitemapsController#show` renders `/sitemap/sitemap.xml` on each request. There is no gem, job or file on disk.

- **Listed pages:** only pages an anonymous visitor gets a 200 for. Today that is the root page (priority 1.0, changefreq daily), the `/posts` and `/topics` indexes (priority 0.6, changefreq daily), each topic page (priority 0.6, changefreq weekly, no `lastmod`, since what it lists changes without the topic changing), each [listed](../technologies.md#who-sees-a-technology) technology's page (priority 0.8, changefreq weekly, `lastmod` from the technology's `updated_at`) and each publicly visible post, as [posts.md](../posts.md#status-and-who-sees-and-does-what) defines it (priority 0.8, changefreq weekly, `lastmod` from `updated_at`).
- **Host:** taken from the request (`root_url`). Production's `assume_ssl` makes it https.
- **Caching:** public for one hour, with an ETag over the listed entries, so a conditional repeat request gets a 304.
- **Access:** no sign-in required, and crawler user agents are served.

ADR 0002's URL, `robots.txt` directive, `<link rel="sitemap">` tag and priorities stay.

## Consequences

### Positive
- A fresh container serves the sitemap at once, and a failure is an ordinary request error.
- The listing cannot go stale beyond the cache lifetime.

### Negative
- Each uncached request renders in the app. As entries grow with the data, revisit the query cost and the sitemap protocol's 50,000 URL limit.

## Alternatives Considered
- **Keep the gem and write into `storage/sitemap/` behind a route:** the job and the file remain two failure points that raise no alert.
- **Keep `public/sitemap/`, change its owner and generate at boot or deploy:** the file is still wiped on deploy and still gets the one-year cache header.
