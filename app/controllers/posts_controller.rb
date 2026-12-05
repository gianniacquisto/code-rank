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
      Post.transaction do
        @post.assign_attributes(post_params)
        @post.save or raise ActiveRecord::Rollback
      end
    end

    def post_params
      params.expect(post: [ :title, :summary, :body, technology_ids: [], topic_ids: [] ]).tap do |permitted|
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
