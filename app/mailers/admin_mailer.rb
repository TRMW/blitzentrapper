# frozen_string_literal: true

# Keeps the site's admins up to date by email: a post held for moderation
# (so it doesn't sit in /admin/moderation unseen), every new post that goes
# up on the forum or a show, and setlists that members enter.
#
# Recipients come from ADMIN_EMAIL (one address, or several separated by
# commas); with none set, nothing is sent. An admin isn't emailed about
# their own posts and setlists.
class AdminMailer < ApplicationMailer
  helper :posts

  BODY_PREVIEW_LENGTH = 1500

  def self.recipients
    ENV["ADMIN_EMAIL"].to_s.split(",").map(&:strip).reject(&:blank?)
  end

  def self.enabled?
    configured? && recipients.any?
  end

  # True when the user's own address is one of the recipients.
  def self.recipient?(user)
    email = user&.email.to_s.strip.downcase
    email.present? && recipients.map(&:downcase).include?(email)
  end

  def post_held(post)
    load_post(post)
    mail to: self.class.recipients,
         subject: "Held for moderation: #{@user.login} on \"#{@where}\""
  end

  def post_published(post)
    load_post(post)
    @new_topic = post.postable.is_a?(Topic) && post.postable.posts.first == post
    subject = if @new_topic
      "New topic from #{@user.login}: \"#{@where}\""
    else
      "New post from #{@user.login} on \"#{@where}\""
    end
    mail to: self.class.recipients, subject: subject
  end

  # previous_titles: the show's song titles before the edit.
  def setlist_entered(show, user, previous_titles)
    @show = show
    @user = user
    @where = "#{show.venue}, #{show.city} (#{show.date.strftime('%B %-d, %Y')})"
    @titles = self.class.setlist_titles(show)
    @encore_after = self.class.encore_after(show, @titles.size)
    @previous_titles = previous_titles
    mail to: self.class.recipients,
         subject: "#{previous_titles.empty? ? 'New setlist' : 'Setlist changed'} from #{user.login}: #{@where}"
  end

  def self.setlist_titles(show)
    show.setlistings.reload.includes(:song).map { |setlisting| setlisting.song&.title }.compact_blank
  end

  # How many songs come before the encore, or nil when there's no encore
  # break (the same rule as the setlist widget's displayTracks).
  def self.encore_after(show, count)
    before = show.setlistings.count { |setlisting| setlisting.song&.title.present? && setlisting.position.to_i <= show.encore.to_i }
    before.positive? && before < count ? before : nil
  end

  private

  def load_post(post)
    @post = post
    @user = post.user
    @where = view_context.title_or_venue_text(post)
    @body = plain_text(post.body)
  end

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
