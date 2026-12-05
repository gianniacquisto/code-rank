module ApplicationHelper
  # A day as the pages write it, machine readable too.
  def date_tag(time)
    tag.time l(time.to_date, format: "%B %-d, %Y"), datetime: time.utc.iso8601
  end
end
