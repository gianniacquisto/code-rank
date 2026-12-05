# Posts

What a post is and how the site treats it. The product reasons are in [vision.md](vision.md).

## The record

A post is a title, an optional one-paragraph summary, a body in plain markdown, the technologies and [topics](#topics) its author picks, a status, a license and the date of its first publish. Title, summary and body are limited to 200, 1,000 and 100,000 characters.

- **Address:** `/posts/:slug`. The slug comes from the title, with a number added when it is taken. It follows the title while the post has never been published and is fixed from the first publish on. A removed post keeps its slug, so a published address is never given to another post. For the same reason a user who has posts cannot be deleted. A title with no Latin letters or digits gets the slug `post`.
- **`published_at`** is the first publish and never changes.
- **`license`** is what the post is published under, today always `CC-BY-4.0`.

## Status, and who sees and does what

| Status | Reads it | Edits it | Publishes it |
| --- | --- | --- | --- |
| `draft` | author, admins | author, admins | author |
| `published` | everyone, unless the author is suspended: then admins | author, admins | already published |
| `removed` | admins | admins | nobody |

A post a visitor may not read answers 404, not 403. There is no review before publishing, no unpublish and no delete. Only an admin removes a post, see [Moderation](#moderation).

A post is **publicly visible** when it is `published` and its author is not suspended. That rule is the `Post.publicly_visible` scope (`publicly_visible?` for one post). Anything that shows posts to the public, today the post page, the home page, the post and topic indexes, topic and technology pages, the technology list, the sitemap, the [export](export.md) and the [MCP server](mcp.md), later other listings, goes through it and never filters on the status alone.

## Publishing

Publishing needs a body. The first time, the author agrees to CC BY 4.0; `users.accepted_license_at` and `users.accepted_license` record when and which version, and the question is not asked again.

The publish page tells every author, first time or not, that the post goes out under CC BY 4.0 and links `/license`. That page is open to everyone and states what covers each kind of material: posts, the site's code, the facts fetched from GitHub and the text the site writes itself. Its wording is a legal statement, so a change to it is the owner's decision, and anything that changes what one of those four is licensed under has to change the page too.

An account younger than 7 days publishes at most 3 posts in any 24 hours. The count goes by `published_at`, so a post removed afterwards still counts.

## Moderation

Anyone signed in publishes at once, so admins act afterwards. `/admin` lists the 50 most recently published posts (removed ones included, drafts not), the 50 newest accounts and everyone suspended. A post's page also links an admin to its actions. A guest who asks for anything under `/admin` is sent to sign in; a signed-in user who is not an admin gets 403. Every admin controller inherits `Admin::BaseController`, which is where that is decided. Making someone an admin is the `users:promote` task, see [CONTEXT.md](../CONTEXT.md).

| Action | Applies to | Effect | Reason |
| --- | --- | --- | --- |
| Remove | a `published` post | status `removed`; the row, slug and `published_at` stay | required |
| Restore | a `removed` post | back to `published`, same `published_at` | optional |
| Suspend | a user who is not an admin and not yourself | `users.suspended_at` set, all their sessions deleted | required |
| Unsuspend | a suspended user | `users.suspended_at` cleared | optional |

A suspended user cannot sign in. Their posts keep their status, so a draft stays a draft and a removed post stays removed; they are hidden from everyone but admins through `users.suspended_at`, and unsuspending brings them back as they were. Their [uploaded images](#images) are hidden and come back the same way. Removing a post leaves its images readable. Technologies they added stay.

The sitemap may be cached for an hour, so a hidden post's address can stay listed there that long. The post page itself answers 404 at once.

Each action writes one row to `moderation_events`: the admin (`actor_id`), the action, the post or user (polymorphic target), the reason and the time. The table is append-only (the app refuses to change or delete a row) and is the only place a reason is kept. A post's or user's admin page shows its rows. An action that is refused changes nothing and logs nothing.

Moderating technologies and topics is not part of the app yet.

## Topics

A topic is a problem area, such as web dev or vector search: a name, a slug, an optional description, an optional parent and a `reviewed` flag.

- **Nesting is one level:** a root and its children. A parent must be a root, and a topic with children cannot be given a parent.
- **Name** is unique whatever its case (an index on `lower(name)` holds that, for Latin letters), and at most 100 characters.
- **Address:** `/topics/:slug`. The slug is the parameterized name and follows it. It is unique and never numbered: a name that gives a taken slug, no slug at all (no Latin letters or digits) or `new` is refused.
- **`reviewed`** marks a topic an admin stands behind. The seeded ones are; nothing in the app creates another or changes the flag yet.

An author attaches existing topics to a post, any number, roots and children alike. The post page lists them.

A topic page is open to everyone, signed in or not. It shows the description, the parent or the children, and the publicly visible posts about the topic, newest first publish first, each once. A root's page counts its children's posts as its own; a child's page does not count its root's. Below them are the 10 technologies most of those posts link, ties by name, each linking its [technology page](technologies.md).

### The starting topics

`db/topics.yml` lists them. `Topic.seed!` inserts the ones that are missing, matched by name whatever its case, and changes none that exist. `db/seeds.rb` calls it, and so did the data migration that brought the list to production, which only runs `db:prepare` and so never seeds an existing database. Editing the file therefore reaches new databases only: bringing a later addition to production takes a new migration.

## Writing

The post form's body is a textarea, and `#post_body` stays the one thing that is saved. With script, `app/javascript/live_editor.js` hides it and draws a live editor in its place: one surface holding the plain markdown, each line styled as it will read, with its markers shown only on the line the cursor is in. Without script, or in a browser without `contenteditable="plaintext-only"`, the textarea is the editor.

- `/` at the start of a line or after a space (never in code) opens a menu of blocks: text, headings, lists, to-do, quote, code block, [Mermaid diagram](#diagrams-and-the-content-security-policy), [Image...](#images) and divider. It offers only what [rendering](#rendering) draws.
- The saved body is exactly the markdown as typed, hidden markers included. Replacing a selection, deleting a selection or a line break, pasting, copying, cutting and dragging all work on the markdown by position, never on what is drawn, so copying or dragging out of the editor gives markdown. Typing at a bare cursor and deleting inside the cursor's line (a character, a whole emoji, a word, to the line's edge) are left to the browser: the cursor's line draws all its markers, so the browser's edit there matches a plain textarea. A key an input method has taken (keyCode 229, as Safari sends the Return that confirms a candidate) is the input method's, never a new line. A selection across lines that reaches the first or last drawn character of a line takes the hidden markers there too, so Select All takes everything. A new way of editing has to keep to this: the browser's own editing takes hidden text with it.
- Tab and Shift+Tab indent. Escape, then Tab, leaves the editor, and the editor's accessible description says so.
- There is no preview and no autosave.
- The editor draws a line by its own rules, which are simpler than the renderer's (tables and footnotes show as source), so the post page is what counts.
- The editor never writes a `style` attribute, which the Content Security Policy would refuse: it sets styles through the element's `style` object.

`live_editor.js` and `live_editor.css` are copied from Tandem, carry its commit in their header and are AGPL-3.0-only, unlike the rest of the code. `/license` names both.

## Rendering

The body stays markdown in the database and is rendered on each request: CommonMark with GitHub's tables, strikethrough, autolinks, task lists and footnotes.

- Raw HTML is left out, and the result is sanitized against a list of allowed tags and attributes. Diagrams are drawn afterwards and have their own rule, below.
- Every link in a body carries `rel="nofollow ugc"`, as does the link to the author. Links to technology and topic pages are the site's own and carry none.
- Only images served by this site are shown, which includes [uploaded ones](#images). An image elsewhere becomes a link to it.
- Headings get an `h-` prefixed id and a link to themselves.
- Code blocks are not syntax highlighted.
- A body is shown as its source, not as markdown, when rendering it would cost too much:
  - it nests more than 100 levels deep;
  - one of its lines holds more than 200 `|` characters, code blocks included (the renderer's time grows with the square of a table's columns);
  - the HTML it renders to is over 500,000 bytes or holds more than 20,000 `<`, so roughly 10,000 elements (short table rows are padded to the header's width and footnote references multiply, so a few kilobytes can become megabytes).

The limits exist because there is no render cache: every request pays for the whole render. A new step in the rendering has to stay linear in the size of the body.

## Images

A signed-in user adds an image with the file input on the post form. It uploads at once and writes `![name](/uploads/...)` into the body on a line of its own, at the cursor, or at the end when the cursor has never been in the body. "Image..." in the [editor's menu](#writing) opens the same input. The upload stays even if the post is never saved.

### What is accepted

PNG, WebP and SVG, up to 2 MB a file and 50 MB per user in total. There is no way to delete an upload yet, so the total only grows. The type is read from the bytes, never from the file's name or the type the browser sends: PNG and WebP by their signature, SVG by parsing it as XML with an `svg` root in the SVG namespace. PNG and WebP files are not decoded or re-encoded, so their metadata stays.

An SVG is refused, never cleaned, when it holds any of:

- a `script` or `foreignObject` element, or any HTML element;
- an attribute starting `on`, an `href` (under any prefix) that is not a `#fragment` in the same file, `xml:base`, or an animation that writes to a link or a handler;
- a processing instruction other than the XML declaration, such as `xml-stylesheet`;
- DTD declarations (`<!ENTITY`, `<!ATTLIST` and the like; a doctype without them is fine);
- an encoding other than UTF-8, or an undeclared namespace prefix.

So an SVG that links out, embeds a `data:` image or draws its labels as HTML (some diagram tools do by default) has to be exported without those, or as PNG.

### Where they live and how they are served

Each file is a plain file at `storage/uploads/<year>/<random>.<ext>`, on the persistent volume in production, and is served at `/uploads/<year>/<random>.<ext>`. That address is what post bodies hold, so it has to keep working. The `uploads` table records the owner, path, size and type; there are no Active Storage records. A backup of the site needs `storage/uploads` as well as the database.

Anyone with the address can read an upload, a draft's included, unless its owner is suspended: then only admins can. An upload is not tied to a post, which is why removing a post does not hide its images.

Every upload is served with `Content-Security-Policy: sandbox; default-src 'none'; style-src 'unsafe-inline'`, `X-Content-Type-Options: nosniff` and `Content-Disposition: inline`, so one opened directly runs no script and loads nothing, whatever got onto the volume. `Cache-Control` is `private, max-age=86400`: no shared cache keeps a copy, but a browser that has seen an image may go on showing it for a day after it is hidden.

kamal-proxy refuses any request body over 3 MB (`proxy.buffering.max_request_body` in `config/deploy.yml`), so a much too large file never reaches the app.

## Diagrams and the Content Security Policy

A fenced `mermaid` block is drawn in the reader's browser. The mermaid build is vendored in `vendor/javascript/`, with its license, and its version is in the file name. Only the page of a post with a diagram loads it.

Mermaid styles what it draws with inline styles, so that page, and no other, sends `style-src 'self' 'unsafe-inline'` without a style nonce. A browser keeps the policy of the document it loaded, so the page asks Turbo for a full load on the way in and turns Turbo off for its own links and forms on the way out.

Mermaid runs with `securityLevel: "strict"`, and a diagram's own directives and front matter cannot change its security settings, label rule, theme CSS or fonts.

A label may hold text, `<br>` and plain text formatting (`b`, `strong`, `i`, `em`, `u`, `s`, `del`, `sub`, `sup`, `code`, `p`, `span`), without attributes. Any other HTML is dropped, mostly keeping its text, so a label cannot put a form, an image or a style of its author's on the page. `$$` math is not supported, since it needs what the rule drops. Mermaid's own diagram statements, such as `style` and `classDef`, still colour the drawing.

To upgrade mermaid, take `dist/mermaid.min.js` and `LICENSE` from the `mermaid` package on npm, rename them to the new version, and update the name in the post page. `bin/importmap audit` does not see this file, so nothing reports an advisory against it. The label rule relies on mermaid's `dompurifyConfig`, so after an upgrade run the system tests, which put HTML into labels.

## Where else posts appear

These pages are open to everyone and show publicly visible posts only, newest first publish first. A post in a list shows its title, author, date, summary and technologies.

- `/`, the home page, says what Code Rank is, lists the 10 latest posts with a link to all of them, lists the root topics in name order, each with its post count and a link to `/topics`, and says how to connect an agent to the [MCP server](mcp.md).
- `/posts` lists every post, without paging.
- `/topics` lists every topic, each root followed by its children (indented), with post counts. A count includes the children's posts as the [topic page](#topics) does, and zero is shown.
- Topic and technology pages list their posts.

The nav links the home page (the brand), Posts, Topics and Technologies; a signed-in user also gets "Write a post", and an admin "Admin". The sitemap lists `/`, `/posts`, `/topics`, `/license`, every topic and technology page and every publicly visible post. Every page ends in a footer that links `/license` and the source repository. [`/export.json`](export.md) carries every publicly visible post with its whole body, but not the [image files](export.md#uploaded-images) the body links to, and the [MCP server](mcp.md) searches and answers the same posts for agents. No page lists an author's drafts, so an author finds one again only by its address.
