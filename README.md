# Code Rank

The goal of Code Rank is to be a place to rank and review open source software.

I am building this site in open source in order to demystify building a website/webapp from scratch.

## What this is

Code Rank is a Ruby on Rails 8 app. The product brief, what the site is becoming and why, is in [docs/vision.md](docs/vision.md).

## Run it locally

**Prerequisites.** macOS with Homebrew, or any OS with a Ruby version manager. SQLite3 comes with macOS.

**Ruby.** `.ruby-version` is the only place the Ruby version lives. Use any version manager that reads it:

- mise: `brew install mise`, then `mise settings set idiomatic_version_file_enable_tools ruby` (one time, so mise reads `.ruby-version`), then `mise install`.
- rbenv or asdf read `.ruby-version` with no extra step.

**Bundler.** The `BUNDLED WITH` line at the bottom of `Gemfile.lock` names the Bundler version. Install that version: `gem install bundler:<version>`.

**Setup and server.**

- `bin/setup` installs the gems, runs `db:prepare` (which seeds the technologies), and starts the server. `bin/setup --skip-server` does the same without starting the server.
- `bin/dev` starts the server on http://localhost:3000.

**Tests and checks.**

- `bin/rails test` runs the tests.
- `bin/ci` runs the whole local CI (`config/ci.rb`): setup, rubocop, the importmap audit, brakeman, the queue batch check, the tests, and the seeds.

**Working in a git worktree.** Under a hidden path such as `.claude/worktrees/...`, `bin/rubocop` reports 22 `Layout/SpaceInsideArrayLiteralBrackets` offenses in `db/schema.rb`, `db/cache_schema.rb` and `db/cable_schema.rb`. They do not appear in CI or in the main checkout, so ignore them.
