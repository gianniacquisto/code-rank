# Code Rank

The goal of Code Rank is to be a place to rank and review open source software.

I am building this site in open source in order to demystify building a website/webapp from scratch.

## What this is

Code Rank is a Ruby on Rails 8 app. The product brief, what the site is becoming and why, is in [docs/vision.md](docs/vision.md). How posts behave, are rendered and draw diagrams is in [docs/posts.md](docs/posts.md). What a technology is and how its GitHub facts are fetched is in [docs/technologies.md](docs/technologies.md). The whole public dataset downloads as JSON from `/export.json`, described in [docs/export.md](docs/export.md). AI agents search and read the posts over MCP at `https://code-rank.com/mcp`, whose contract is [docs/mcp.md](docs/mcp.md).

## Connect your agent

The MCP server is read-only and needs no account. Claude Code:

```sh
claude mcp add --transport http code-rank https://code-rank.com/mcp
```

Cursor, in `~/.cursor/mcp.json` or a project's `.cursor/mcp.json`:

```json
{
  "mcpServers": {
    "code-rank": { "url": "https://code-rank.com/mcp" }
  }
}
```

## Run it locally

**Prerequisites.** macOS with Homebrew, or any OS with a Ruby version manager. SQLite3 comes with macOS.

**Ruby.** `.ruby-version` is the only place the Ruby version lives. The steps below use mise with zsh, the macOS default shell.

1. Install mise and activate it in your shell (one time):

   ```sh
   brew install mise
   echo 'eval "$(mise activate zsh)"' >> ~/.zshrc
   ```

2. Open a new terminal, so the activation takes effect. Without it, `ruby` is still the macOS system Ruby and the commands below fail. For another shell, see [mise's activation docs](https://mise.jdx.dev/getting-started.html).

3. In the repo root, tell mise to read `.ruby-version` (one time), install that Ruby, and check it:

   ```sh
   mise settings set idiomatic_version_file_enable_tools ruby
   mise install
   ruby -v
   ```

   `ruby -v` should print the version named in `.ruby-version`.

Another version manager works too if it takes the version from `.ruby-version` (rbenv does) and is set up in your shell by its own install instructions.

Run the remaining commands from the repo root, in that shell.

**Bundler.** The `BUNDLED WITH` line at the bottom of `Gemfile.lock` names the Bundler version. Install that version: `gem install bundler:<version>`.

**Setup and server.**

- `bin/setup` installs the gems, runs `db:prepare` (which seeds the technologies and the starting topics), and starts the server. `bin/setup --skip-server` does the same without starting the server.
- `bin/dev` starts the server on http://localhost:3000.

**Signing in.** GitHub is the only way to sign in. To sign in on your machine you need the id and secret of the development GitHub OAuth app (callback `http://localhost:3000/auth/github/callback`) in `config/credentials/development.yml.enc`, under:

```yaml
github:
  client_id: ...
  client_secret: ...
```

Edit that file with `bin/rails credentials:edit --environment development`. Its key is `config/credentials/development.key`, which is never committed. Without the pair the app still runs, but signing in stops with "GitHub sign-in did not complete." The tests need neither the file nor the key.

**Admin pages.** After signing in once, `bin/rails "users:promote[your_github_username]"` makes your account an admin, which opens `/admin`.

**Tests and checks.**

- `bin/rails test` runs the tests.
- `bin/ci` runs the whole local CI (`config/ci.rb`): setup, rubocop, the importmap audit, brakeman, the queue batch check, the tests, the seeds, and the system tests, which need Chrome.

**Working in a git worktree.** Under a hidden path such as `.claude/worktrees/...`, `bin/rubocop` reports `Layout/SpaceInsideArrayLiteralBrackets` offenses in `db/schema.rb`, `db/cache_schema.rb` and `db/cable_schema.rb`. They do not appear in CI or in the main checkout, so ignore them.
