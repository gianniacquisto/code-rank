class PostsController < ApplicationController
  include PostScoped

  allow_unauthenticated_access only: %i[ index show ]
  before_action -> { set_post params[:slug] }, only: %i[ show edit update ]
  before_action :require_editor, only: %i[ edit update ]

  def index
    @posts = Post.publicly_visible.for_listing
  end

  def show
    @markdown = PostMarkdown.new(@post.body)
    allow_inline_styles if @markdown.diagram?
  end

  def new
    @post = Current.user.posts.new
  end

  def create
    @post = Current.user.posts.new
    if save_post
      redirect_to @post, notice: "Draft saved."
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
  end

  # The post page for what is in the form. The post is a new one that is never saved,
  # also from the edit form, so nothing of the post being edited changes.
  def preview
    @post = Current.user.posts.new(post_params.slice(:title, :summary, :body))
    # Rendering costs by the size, so what could not be saved is not rendered.
    @post.validate
    too_long = @post.errors.select { |error| error.type == :too_long }
    return render plain: too_long.map(&:full_message).to_sentence, status: :unprocessable_entity if too_long.any?

    @preview = true
    @markdown = PostMarkdown.new(@post.body)
    # In memory only, on a new record.
    @post.technologies = Technology.where(id: picked_technology_ids | @markdown.technology_ids).to_a
    @post.topics = Topic.where(id: post_params.fetch(:topic_ids, []) | @markdown.topic_ids).to_a
    allow_inline_styles if @markdown.diagram?
    render :show
  end

  def update
    if save_post
      redirect_to @post, notice: "Saved."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  private
    def require_editor
      head :forbidden unless @post.editable_by?(Current.user)
    end

    # Assigning technology_ids or topic_ids to a saved post writes at once, so a post that does not validate rolls it back.
    def save_post
      # What the [[ menu's Create was picked for. The form keeps it when the post does not save.
      @new_technologies = post_params.fetch(:new_technologies, [])
      Post.transaction do
        attributes = post_params.except(:new_technologies)
        # Only when sent: assigning an empty list would remove the joins.
        attributes[:technology_ids] = picked_technology_ids if attributes.key?(:technology_ids)
        @post.assign_attributes(attributes)
        @post.save or raise ActiveRecord::Rollback
        join_linked
        true
      end
    end

    # What the body links is joined too, after creating what the author chose to create. Taking a link out leaves the join to the author.
    # After the save, so only a body of an allowed size is rendered.
    def join_linked
      markdown = PostMarkdown.new(@post.body)
      if @new_technologies.any? && Technology.create_chosen(markdown.unknown_technology_names, chosen: @new_technologies).any?
        # Rendered again, now that the new names resolve.
        markdown = PostMarkdown.new(@post.body)
      end
      @post.technology_ids |= markdown.technology_ids
      @post.topic_ids |= markdown.topic_ids
    end

    # The technology ids sent that this user may pick for @post. The others are dropped, so a guessed
    # id neither shows a hidden name nor joins it.
    def picked_technology_ids
      Technology.choosable(Current.user, @post).where(id: post_params.fetch(:technology_ids, [])).ids
    end

    def post_params
      params.expect(post: [ :title, :summary, :body, technology_ids: [], topic_ids: [], new_technologies: [] ]).tap do |permitted|
        # A repeated id would insert the same join row twice. Compared as numbers: "7" and "07" are one.
        %i[ technology_ids topic_ids ].each do |key|
          permitted[key] = permitted[key].compact_blank.map(&:to_i).uniq if permitted.key?(key)
        end
      end
    end

    # Mermaid styles what it draws with inline <style> and style attributes. Only the
    # page of a post with a diagram allows them. The style nonce has to go too:
    # a browser ignores 'unsafe-inline' where a nonce is present.
    def allow_inline_styles
      policy = request.content_security_policy.clone
      policy.style_src :self, :unsafe_inline
      request.content_security_policy = policy
      request.content_security_policy_nonce_directives = %w[script-src]
    end
end
