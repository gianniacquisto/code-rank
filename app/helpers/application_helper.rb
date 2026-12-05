module ApplicationHelper
  # The description of a page that has none of its own, the sentence the home page leads with.
  DEFAULT_DESCRIPTION = "Code Rank is open knowledge on technology choices: practitioners write up what they built and why they chose its parts, " \
    "and anyone, people or AI agents, can read it.".freeze

  # A day as the pages write it, machine readable too.
  def date_tag(time)
    tag.time l(time.to_date, format: "%B %-d, %Y"), datetime: time.utc.iso8601
  end
end
