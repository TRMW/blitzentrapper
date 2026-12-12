# frozen_string_literal: true

# Tells moderators when SpamCheck holds a post, so it doesn't sit in the
# queue (/admin/moderation) unseen. Recipients come from MODERATION_EMAIL
# (one address, or several separated by commas); with none set, nothing is
# sent.
class ModerationMailer < ApplicationMailer
  helper :posts

  BODY_PREVIEW_LENGTH = 1500

  def self.recipients
    ENV["MODERATION_EMAIL"].to_s.split(",").map(&:strip).reject(&:blank?)
  end

  def self.enabled?
    configured? && recipients.any?
  end

  def post_held(post)
    @post = post
    @user = post.user
    @where = view_context.title_or_venue_text(post)
    @body = plain_text(post.body)
    mail to: self.class.recipients,
         subject: "Held for moderation: #{@user.login} on \"#{@where}\""
  end

  private

  # The post as plain text, keeping its paragraphs and showing where its
  # links go, cut short if it's long.
  def plain_text(html)
    text = html.to_s
      .gsub(%r{<a\b[^>]*\bhref=["']([^"']+)["'][^>]*>(.*?)</a>}im) { "#{$2} (#{$1})" }
      .gsub(%r{<br\s*/?>|</li>}i, "\n")
      .gsub(%r{</(?:p|div|h\d|blockquote|ul|ol)>}i, "\n\n")
    text = ActionController::Base.helpers.strip_tags(text)
    text = CGI.unescapeHTML(text).gsub(/[ \t]+\n/, "\n").gsub(/\n{3,}/, "\n\n").strip
    text.truncate(BODY_PREVIEW_LENGTH, separator: " ")
  end
end
