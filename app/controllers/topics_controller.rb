class TopicsController < ApplicationController
  before_action :store_location, only: [ :index, :show ]
  before_action :require_user, only: %i[new create]
  before_action :require_admin, only: %i[edit update destroy]

  def index
    @topics = index_topics
    @topic = Topic.new
    @topic.posts.build
  end

  def show
    @topic = Topic.find_by_slug(params[:id]) or raise ActiveRecord::RecordNotFound
    @posts = @topic.posts.includes(user: { avatar_attachment: :blob })
      .select { |post| post.visible_to?(current_user, admin: is_admin) }
    return render_404 if @posts.empty?

    @post = Post.new
  end

  def new
    @topic = Topic.new
    @topic.posts.build
  end

  def create
    if topic_params[:title].include? "bitcoin"
      current_user.destroy
      logger.info "Nuked bitcoin poster: #{current_user.inspect}"
      redirect_to root_path, alert: "Only spammers post about bitcoin here. You are nuked!"
      return
    end

    @topic = Topic.new(topic_params)
    @topic.posts.each { |post| post.user = current_user }
    if @topic.save
      redirect_to @topic, notice: held_notice(@topic.posts.first) || "Topic posted!"
    else
      render :new
    end
  end

  def edit
    @topic = Topic.find_by_slug(params[:id])
  end

  def update
    @topic = Topic.find(params[:id])
    if @topic.update(topic_params)
      redirect_to @topic, notice: "Topic updated."
    else
      render :edit
    end
  end

  def destroy
    @topic = Topic.find(params[:id])
    @topic.destroy
    redirect_to topics_url, alert: "Topic deleted."
  end

  def search
    @query = params[:query].strip if params[:query]

    if @query.blank?
      if request.xhr?
        @topics = index_topics
      else
        redirect_to topics_url and return
      end
    else
      @topics = Topic.with_visible_posts.includes(:posts).where("title ILIKE ? AND posts.postable_id IS NOT NULL", "%#{@query}%").references(:posts).paginate(page: params[:page], per_page: 40)
    end

    if request.xhr?
      render partial: "search_results", layout: false
    else
      @topic = Topic.new
      @topic.posts.build
      render :index
    end
  end

  # Redirect URLs like this one:
  # http://forum.blitzentrapper.net/topic.php?id=128
  def redirect_by_id
    topic = Topic.find(params[:id])
    redirect_to action: "show", id: topic, status: :moved_permanently
  end

  private

  def topic_params
    # It's mandatory to specify the nested attributes that should be permitted.
    # If you use `permit` with just the key that points to the nested attributes hash,
    # it will return an empty hash.
    # The author comes from the session, not the form (see create).
    params.require(:topic).permit(:title, posts_attributes: [ :body ])
  end

  def index_topics
    Topic.with_visible_posts.includes(posts: :user).paginate(page: params[:page], per_page: 20)
  end
end
