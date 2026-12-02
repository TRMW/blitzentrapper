# The moderation queue: first posts that SpamCheck held back. Admins review
# them at /admin/moderation.
class ModerationController < ApplicationController
  skip_after_action :count_page_view
  before_action :require_admin

  def index
    @posts = Post.held.includes(:postable, user: { avatar_attachment: :blob }).order(:created_at)
  end

  def approve
    post = Post.held.find(params[:id])
    post.approve!
    logger.info "Approved held post #{post.id} by #{post.user.login}"
    redirect_to moderation_path, notice: "Approved #{post.user.login}'s post."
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
    redirect_to moderation_path, notice: message
  end

  private

  def spammer_deletable?(user)
    user.present? && !Post.where(user_id: user.id, visible: true).exists? &&
      !is_band_member(user) && !is_team_member(user)
  end
end
