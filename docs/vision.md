# What Code Rank is becoming

Decided 2026-12-03 in a grilling session on COD-15. This file is the product brief; tickets on the board implement it.

## The idea

Code Rank is an **open, public body of knowledge about technology choices in software and IT**, written by the people who made those choices. Practitioners publish posts about systems they built: the architecture, the technologies, real numbers, what worked and what they would change.

It is read two ways, from one store:

- **The website**, for people.
- **An MCP server**, for AI agents. A developer working with an agent asks "I want to build an application like this, how might I do it?", and the agent looks the question up in Code Rank instead of relying only on what the model remembers. This matters most for smaller models.

Code Rank is an MCP service with a website, not only a website.

## Scope

All of software and IT. The first focus is **AI, data and web development**.

## Vocabulary

- **Post**: prose (markdown, with diagrams) about something the author built or learned. The post is the unit of contribution; there is no separate case study or project record.
- **Technology**: one piece of software, such as PostgreSQL, Vite, pgvector or Kafka. Hosted offerings (Neon, RDS) and add-ons (pgvector) are technologies too, joined by typed links ("based on", "extends").
- **Topic**: a problem area, such as web dev, vector search, event streaming or LLMs. Topics can nest.
- **Architecture** (stage 2): an architecture type, such as Lambda architecture or RAG, with different implementations. An implementation is described by a post and the technologies it links.
- **Organization** (later): who makes or sells a technology.

## Principles

- **Open data.** Content is licensed CC BY 4.0; contributors agree when they publish. The whole dataset is downloadable as JSON.
- **Self-publishing, moderated afterwards.** Anyone signed in can publish immediately. The admin can remove posts, suspend users, and edit or merge technologies and topics. Automatic moderation comes later.
- **External sign-in only.** GitHub first, Google and Apple later. No email and password accounts.
- **Live facts are fetched, not copied.** A technology's GitHub star count comes from GitHub, not from Code Rank's own star button (removed).
- **No lock-in to the current stack.** The MVP runs on the existing Rails app, but posts are plain markdown, images are plain files, pages are server-rendered HTML with small plain JavaScript, and the MCP contract is documented. The JSON export doubles as the migration path for a possible rewrite (COD-16).

## Stages

### Stage 1: the MVP

- Sign in with GitHub; email and password login removed.
- Anyone signed in writes and publishes posts in an in-app markdown editor (a plain textarea with a `/` menu of blocks), with mermaid diagrams and image uploads (PNG, SVG, WebP, up to 2 MB).
- Posts link technologies and topics through a `[[` link menu and a tag field. A technology that does not exist yet is created immediately and marked unreviewed.
- Technology pages list the posts that link to them, with GitHub's star count. Topic pages list their posts. The home page shows the latest posts and the topics.
- Moderation: an admin role that can remove and restore posts, suspend users, and edit or merge technologies and topics; a daily limit of 3 posts for new accounts; `rel="nofollow ugc"` on links in posts; an admin page of recent posts and new technologies.
- A read-only, unauthenticated, IP rate-limited MCP server at `https://code-rank.com/mcp` with `search_posts`, `get_post`, `list_topics` and `get_technology`.
- A JSON export of the dataset under CC BY 4.0.

### Stage 2

- Architecture types and their implementations.
- Structured data on posts (components and roles, constraints, numbers, outcome): extracted by agents that read posts, and editable by authors.

### Later

- The contribution flow for new technologies and architectures, designed properly: it decides whether contributors come at all.
- Organizations, more sign-in providers, automatic moderation, reports from readers, agents writing through MCP.

## How we know the MVP worked

Within about a month of launch:

- The founder has published 3 posts with real numbers about systems they built.
- At least one person the founder does not know has published a post.
- Claude Code, connected to the MCP server, answered a real technology question by citing a post.

If none of that happens, the idea is reconsidered before any stage 2 work.
