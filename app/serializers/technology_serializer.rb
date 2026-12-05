# A technology with its sources as a list (ADR 0003), see docs/export.md.
class TechnologySerializer
  # +listed_ids+ holds those of the technology's link targets that may be named.
  def self.call(technology, urls:, listed_ids:)
    {
      slug: technology.to_param,
      url: urls.technology_url(technology),
      name: technology.name,
      reviewed: technology.reviewed,
      description: technology.description,
      homepage_url: technology.homepage_url,
      sources: sources(technology),
      links: technology.links.select { |link| listed_ids.include?(link.to_id) }.map { |link| { kind: link.kind, to: link.to.to_param } }.sort_by { |link| link.values_at(:to, :kind) },
      created_at: technology.created_at.utc.iso8601(6),
      updated_at: technology.updated_at.utc.iso8601(6)
    }
  end

  def self.sources(technology)
    return [] unless technology.github_repo

    [ {
      kind: "github",
      id: technology.github_repo,
      url: technology.github_url,
      stars: technology.github_stars,
      description: technology.github_description,
      archived: technology.github_archived,
      pushed_at: technology.github_pushed_at&.utc&.iso8601(6),
      license: technology.github_license,
      language: technology.github_language,
      fetched_at: technology.github_fetched_at&.utc&.iso8601(6)
    } ]
  end
  private_class_method :sources
end
