# Decides whether a new forum post waits in the moderation queue
# (/admin/moderation) before anyone else can see it.
#
# Only a user's first post is checked: once a moderator approves one post,
# that user posts freely. A first post is held when the post (or the title of
# the topic it starts) or the author's profile has spammy text: links to other
# sites, or words spammers use. Signup checks (reCAPTCHA, honeypot, timer)
# stop bots; this catches people paid to sign up and post by hand.
class SpamCheck
  # Whole words or phrases, matched case-insensitively.
  SPAM_TERMS = [
    "casino", "gambling", "betting", "sportsbook", "slots?", "poker", "jackpot",
    "porn", "xxx", "escorts?", "viagra", "cialis", "pharmacy", "pills?",
    "loans?", "payday", "credit repair", "crypto", "bitcoin", "forex", "nft",
    "seo", "backlinks?", "unblocked", "online games?", "play (?:it )?(?:now|online|free)",
    "free games?", "essays?", "assignment help", "homework help", "dissertation",
    "replica", "discount", "coupons?", "promo code", "followers", "dating",
    "hookup", "weight loss", "keto", "cbd", "apk", "click here", "visit (?:our|my) (?:site|website)",
    "buy now", "make money", "work from home", "whatsapp", "telegram"
  ].freeze
  SPAM_PATTERN = /\b(?:#{SPAM_TERMS.join("|")})\b/i

  LINK_PATTERN = %r{(?:https?://|www\.)[^\s"'<>]+}i
  # Video embeds and links back to the band's own sites are fine.
  SAFE_LINK_HOSTS = /(?:\A|\.)(?:youtube\.com|youtu\.be|vimeo\.com|blitzentrapper\.net|bandcamp\.com|spotify\.com|instagram\.com)\z/i

  PROFILE_FIELDS = %i[name location occupation interests].freeze

  def self.reasons_to_hold(post)
    new(post).reasons
  end

  def initialize(post)
    @post = post
    @user = post.user
  end

  def reasons
    return [] if @user.nil? || !first_post?

    reasons = []
    links = external_links(@post.body)
    reasons << "post links to #{links.uniq.first(3).join(', ')}" if links.any?
    terms = spam_terms(post_text)
    reasons << "post mentions #{terms.join(', ')}" if terms.any?
    reasons << "profile website #{@user.url.strip}" if @user.url.present?
    PROFILE_FIELDS.each do |field|
      value = @user.public_send(field).to_s
      next if value.blank?

      found = spam_terms(value) + external_links(value)
      reasons << "profile #{field} mentions #{found.uniq.join(', ')}" if found.any?
    end
    reasons
  end

  private

  # True when the author has no approved posts yet.
  def first_post?
    scope = Post.where(user_id: @user.id, visible: true)
    scope = scope.where.not(id: @post.id) if @post.persisted?
    !scope.exists?
  end

  def post_text
    title = @post.postable.is_a?(Topic) ? @post.postable.title : nil
    [ title, ActionController::Base.helpers.strip_tags(@post.body.to_s) ].compact.join(" ")
  end

  def spam_terms(text)
    text.scan(SPAM_PATTERN).map(&:downcase).uniq
  end

  def external_links(text)
    text.to_s.scan(LINK_PATTERN).reject { |link| safe_link?(link) }
  end

  def safe_link?(link)
    address = link.match?(%r{\Ahttps?://}i) ? link : "http://#{link}"
    host = URI.parse(address).host.to_s
    host.match?(SAFE_LINK_HOSTS)
  rescue URI::InvalidURIError
    false
  end
end
