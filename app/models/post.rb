class Post < ActiveRecord::Base
  belongs_to :user, autosave: true
  belongs_to :postable, polymorphic: true, autosave: true, optional: true
  validates_presence_of :body
  scope :visible, -> { where(visible: true) }
  # Posts waiting in the moderation queue (see SpamCheck).
  scope :held, -> { where(visible: false).where.not(held_reason: nil) }
  before_create :hold_if_spammy
  after_create :update_postable_freshness, if: :visible?
  after_create_commit :notify_admins
  after_destroy :update_postable_on_destroy

  # Returns the id of the earliest post in each of the given topics/shows,
  # in one query instead of one per postable.
  def self.first_post_ids_for(postables)
    return Set.new if postables.empty?

    where(postable: postables)
      .reorder(:postable_type, :postable_id, :created_at, :id)
      .pluck(Arel.sql("DISTINCT ON (postable_type, postable_id) posts.id"))
      .to_set
  end

  def self.set_visibility
    for post in Post.all
      post.visible = true
      post.save
    end
  end

  def held?
    !visible? && held_reason.present?
  end

  # Who can see this post: everyone once it's visible; while it's held, its
  # author (so they know it's waiting) and admins.
  def visible_to?(user, admin: false)
    visible? || admin || (held? && user.present? && user_id == user.id)
  end

  def approve!
    transaction do
      update!(visible: true, held_reason: nil)
      update_postable_freshness
    end
  end

  def hold_if_spammy
    reasons = SpamCheck.reasons_to_hold(self)
    return if reasons.empty?

    self.visible = false
    self.held_reason = reasons.join("; ").truncate(255)
  end

  # Emails the admins (ADMIN_EMAIL) about a new post: one held for
  # moderation, or one that went straight up (unless an admin wrote it).
  def notify_admins
    return unless AdminMailer.enabled? && user.present?

    if held?
      AdminMailer.post_held(self).deliver_later
    elsif visible? && !AdminMailer.recipient?(user)
      AdminMailer.post_published(self).deliver_later
    end
  rescue StandardError => e
    # A mail problem must never stop someone posting.
    logger.error("Admin email for post #{id} failed: #{e}")
    Sentry.capture_exception(e) if defined?(Sentry)
  end

  def update_postable_freshness
    postable.last_post_date = [ postable.last_post_date, created_at ].compact.max
    postable.save
  end

  def update_postable_on_destroy
    return if postable.nil?

    if postable.posts.empty?
      if postable.is_a? Topic
        # Delete topic if this was the only post
        postable.destroy
      else
        postable.last_post_date = nil
      end
    else
      postable.last_post_date = postable.posts.visible.last&.created_at
    end
    postable.save
  end
end
