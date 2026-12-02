class PostsController < ApplicationController
  POSTABLE_TYPES = %w[Topic Show].freeze

  before_action :require_user, except: :index
  before_action :load_own_post, only: %i[edit update destroy]

  # for the atom feed
  def index
    @posts = Post.visible.includes(:user, :postable).order(created_at: :desc).limit(30)
    respond_to do |format|
      format.atom # feed.atom.builder
    end
  end

  def new
    @post = Post.new
  end

  def create
    return head :bad_request unless POSTABLE_TYPES.include?(params.dig(:post, :postable_type))

    @post = Post.new(post_params.merge(user: current_user))
    if @post.save
      redirect_to @post.postable, notice: held_notice(@post) || "Posted!"
    else
      render :new
    end

  rescue ActiveRecord::RecordNotUnique
    # Try to manually increment ID here to fix conflict with manual IDs
    # from restored forum posts. Should be able to delete this check eventually.
    @post.id = Post.maximum(:id) + 1
    retry
  end

  def edit
  end

  def update
    if params[:topic]
      @post.postable.update(topic_params)
    end

    if @post.update(post_params)
      redirect_to @post.postable, notice: "Post updated!"
    else
      render :edit
    end
  end

  def destroy
    @post.destroy
    redirect_to @post.postable, alert: "Post deleted."
  end

  private

  # Only the post's author or an admin may change or delete it.
  def load_own_post
    @post = Post.find(params[:id])
    return if is_current_user(@post.user) || is_admin

    redirect_to @post.postable || root_path, alert: "You can only change your own posts."
  end

  def topic_params
    params.require(:topic).permit(:title)
  end

  # The author is always the signed-in user, never a form field. A post
  # can't be moved to another topic or show once it exists.
  def post_params
    permitted = action_name == "create" ? %i[body postable_id postable_type] : %i[body]
    params.require(:post).permit(*permitted)
  end
end
