# The moderation queue: first posts that SpamCheck held back. Admins review
# it at /admin/moderation. The daily triage job reviews it through the same
# URLs as JSON, signing in with the MODERATION_API_TOKEN bearer token.
class ModerationController < ApplicationController
  skip_forgery_protection if: :api_token_request?
  skip_after_action :count_page_view
  before_action :require_moderator

  def index
    @posts = Post.held.includes(:postable, user: { avatar_attachment: :blob }).order(:created_at)
    respond_to do |format|
      format.html
      format.json { render json: { held_posts: @posts.map { |post| held_post_json(post) } } }
    end
  end

  def approve
    post = Post.held.find(params[:id])
    post.approve!
    logger.info "Approved held post #{post.id} by #{post.user.login}"
    respond_with_result(post, "approved", "Approved #{post.user.login}'s post.")
  end

  # Deletes the post. With delete_user=1, also deletes the author, but only
  # when they have no approved posts (so a regular can never be wiped out).
  def reject
    post = Post.held.find(params[:id])
    user = post.user
    post.destroy
    deleted_user = ActiveModel::Type::Boolean.new.cast(params[:delete_user]) && spammer_deletable?(user)
    user.destroy if deleted_user
    logger.info "Rejected held post #{post.id} by #{user.login}#{' and deleted the user' if deleted_user}"
    message = deleted_user ? "Deleted #{user.login}'s post and account." : "Deleted #{user.login}'s post."
    respond_with_result(post, deleted_user ? "rejected_and_user_deleted" : "rejected", message)
  end

  private

  def require_moderator
    return if api_token_request? || is_admin

    respond_to do |format|
      format.html { require_admin }
      format.json { head :unauthorized }
    end
  end

  def api_token_request?
    return @api_token_request if defined?(@api_token_request)

    expected = ENV["MODERATION_API_TOKEN"].to_s
    given = request.authorization.to_s.delete_prefix("Bearer ")
    @api_token_request = request.format.json? && expected.length >= 32 &&
      ActiveSupport::SecurityUtils.secure_compare(given, expected)
  end

  def spammer_deletable?(user)
    user.present? && !Post.where(user_id: user.id, visible: true).exists? &&
      !is_band_member(user) && !is_team_member(user)
  end

  def respond_with_result(post, status, message)
    respond_to do |format|
      format.html { redirect_to moderation_path, notice: message }
      format.json { render json: { id: post.id, status: status } }
    end
  end

  def held_post_json(post)
    user = post.user
    {
      id: post.id,
      created_at: post.created_at,
      held_reason: post.held_reason,
      where: post.postable.is_a?(Topic) ? "topic" : "show",
      title: helpers.title_or_venue_text(post),
      starts_topic: post.postable.is_a?(Topic) && post.postable.posts.first == post,
      url: helpers.title_or_venue_link(post),
      body_html: post.body,
      body_text: helpers.strip_tags(post.body.to_s).squish,
      author: {
        login: user.login,
        profile_url: user_url(user),
        signed_up_at: user.created_at,
        email_domain: user.email.to_s.split("@").last,
        website: user.url,
        name: user.name,
        location: user.location,
        occupation: user.occupation,
        interests: user.interests,
        has_avatar: user.avatar.attached?,
        other_held_posts: Post.held.where(user_id: user.id).where.not(id: post.id).count
      }
    }
  end
end
