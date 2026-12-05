# Populates the database with real open-source technologies and the starting topics.
# Safe to run multiple times — uses find_or_create_by for idempotency.
# Usage: bin/rails db:seed

TECHNOLOGIES = [
  # Frameworks
  { name: "rails", github_repo: "rails/rails" },
  { name: "django", github_repo: "django/django" },
  { name: "fastapi", github_repo: "fastapi/fastapi" },
  { name: "express", github_repo: "expressjs/express" },
  { name: "next", github_repo: "vercel/next.js" },
  { name: "spring-boot", github_repo: "spring-projects/spring-boot" },
  { name: "laravel", github_repo: "laravel/laravel" },
  { name: "flask", github_repo: "pallets/flask" },
  { name: "react", github_repo: "facebook/react" },
  { name: "vue", github_repo: "vuejs/core" },

  # Languages & Runtimes
  { name: "typescript", github_repo: "microsoft/TypeScript" },
  { name: "python", github_repo: "python/cpython" },
  { name: "rust", github_repo: "rust-lang/rust" },
  { name: "go", github_repo: "golang/go" },
  { name: "node", github_repo: "nodejs/node" },
  { name: "deno", github_repo: "denoland/deno" },
  { name: "bun", github_repo: "oven-sh/bun" },

  # Databases
  { name: "postgresql", github_repo: "postgres/postgres" },
  { name: "sqlite", github_repo: "sqlite/sqlite" },
  { name: "redis", github_repo: "redis/redis" },
  { name: "mongodb", github_repo: "mongodb/mongo" },
  { name: "mysql", github_repo: "mysql/mysql-server" },

  # DevOps & Infrastructure
  { name: "docker", github_repo: "moby/moby" },
  { name: "kubernetes", github_repo: "kubernetes/kubernetes" },
  { name: "terraform", github_repo: "hashicorp/terraform" },
  { name: "nginx", github_repo: "nginx/nginx" },
  { name: "traefik", github_repo: "traefik/traefik" },

  # CI/CD & Monitoring
  { name: "github-actions", github_repo: "actions/runner" },
  { name: "jenkins", github_repo: "jenkinsci/jenkins" },
  { name: "grafana", github_repo: "grafana/grafana" },
  { name: "prometheus", github_repo: "prometheus/prometheus" },

  # Tooling & Linters
  { name: "pre-commit", github_repo: "pre-commit/pre-commit" },
  { name: "black", github_repo: "psf/black" },
  { name: "eslint", github_repo: "eslint/eslint" },
  { name: "prettier", github_repo: "prettier/prettier" },
  { name: "tailwindcss", github_repo: "tailwindlabs/tailwindcss" },
  { name: "vite", github_repo: "vitejs/vite" },
  { name: "webpack", github_repo: "webpack/webpack" },
  { name: "bundler", github_repo: "rubygems/bundler" },

  # Testing
  { name: "pytest", github_repo: "pytest-dev/pytest" },
  { name: "jest", github_repo: "jestjs/jest" },
  { name: "rspec", github_repo: "rspec/rspec-rails" },
  { name: "cypress", github_repo: "cypress-io/cypress" },
  { name: "playwright", github_repo: "microsoft/playwright" }
]

TECHNOLOGIES.each do |tech|
  next if Technology.find_by("lower(name) = lower(?)", tech[:name])

  Technology.create!(tech.merge(reviewed: true))
end

puts "Seeded #{TECHNOLOGIES.size} technologies."

Topic.seed!

puts "Seeded the topics in db/topics.yml."
