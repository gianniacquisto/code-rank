class TechnologiesController < ApplicationController
  allow_unauthenticated_access only: %i[ index show ]

  # What the list can be sorted by, as it names each.
  SORTS = { "name" => "Name", "stars" => "GitHub stars", "posts" => "Posts" }.freeze

  def index
    @sort = SORTS.key?(params[:sort]) ? params[:sort] : "name"
    @post_counts = Technology.public_post_counts
    @technologies = sorted(Technology.listed.sort_by { |technology| [ technology.name.to_s.downcase, technology.id ] })
  end

  def show
    @technology = Technology.find_by_param!(params[:slug])
    # The action is open to everyone, so nothing has resumed the session yet.
    authenticated?
    raise ActiveRecord::RecordNotFound unless @technology.visible_to?(Current.user)

    posts = @technology.public_posts
    @posts = posts.for_listing
    @topics = Topic.where(id: PostTopic.where(post_id: posts.select(:id)).select(:topic_id)).in_name_order
    @links = TechnologyLink.where(from: @technology).or(TechnologyLink.where(to: @technology)).includes(:from, :to).order(:id).to_a
    seen = Technology.visible_to(Current.user).where(id: @links.flat_map { |link| [ link.from_id, link.to_id ] }).ids.to_set
    @links.select! { |link| seen.include?(link.from_id) && seen.include?(link.to_id) }
  end

  private
    # Most first, ties by name. Without a star count means after every count.
    def sorted(by_name)
      case @sort
      when "stars" then by_name.sort_by.with_index { |technology, place| [ technology.github_stars ? -technology.github_stars : 1, place ] }
      when "posts" then by_name.sort_by.with_index { |technology, place| [ -@post_counts.fetch(technology.id, 0), place ] }
      else by_name
      end
    end
end
