# A live recording of a Blitzen Trapper show on the Internet Archive.
#
# The band has allowed non-commercial taping since 2009, and tapers upload to
# the BlitzenTrapper collection. A nightly sync copies each item's metadata
# here, with the item's track list and photos, and matches it to a show by date, so show
# pages can play it without asking the Archive anything first.
#
# match_status:
#   auto       matched by the sync, shown on the site
#   confirmed  an admin added it to a show, shown, never re-matched
#   unmatched  no show found, or several that nothing tells apart
#   hidden     an admin hid it; the sync never brings it back
#
# There's no review queue: when the sync can't place a recording, or places
# it on a guess, it emails the admins (RecordingsMailer), who fix it from the
# show's edit page.
class ArchiveRecording < ActiveRecord::Base
  STATUSES = %w[auto confirmed unmatched hidden].freeze
  VISIBLE_STATUSES = %w[auto confirmed].freeze
  # The player tabs open on the best-sounding source.
  KINDS = %w[matrix soundboard audience broadcast].freeze
  KIND_ORDER = { "matrix" => 0, "soundboard" => 1, "audience" => 2, "broadcast" => 3 }.freeze

  belongs_to :show, optional: true
  belongs_to :duplicate_of, class_name: "ArchiveRecording", optional: true
  has_many :duplicates, class_name: "ArchiveRecording", foreign_key: :duplicate_of_id,
                        inverse_of: :duplicate_of, dependent: :nullify

  validates :identifier, presence: true, uniqueness: true,
                         format: { with: InternetArchive::IDENTIFIER }
  validates :match_status, inclusion: { in: STATUSES }
  validates :kind, inclusion: { in: KINDS }

  scope :visible, -> { where(match_status: VISIBLE_STATUSES, duplicate_of_id: nil).where.not(show_id: nil) }

  # Best source first, then the newest upload.
  def self.in_player_order(recordings)
    recordings.sort_by do |recording|
      [ KIND_ORDER.fetch(recording.kind, 9), -(recording.archive_updated_at || recording.created_at || Time.at(0)).to_i, recording.identifier ]
    end
  end

  # Matrix, soundboard, FM broadcast or audience, from what the taper wrote.
  def self.kind_for(identifier:, source: nil, lineage: nil, title: nil)
    text = [ identifier, source, title ].compact.join(" ").downcase
    return "matrix" if text.match?(/matrix|\bmtx\b/)
    return "soundboard" if text.match?(/\bsbd\b|soundboard|board feed/)
    return "broadcast" if text.match?(/\bfm\b|broadcast|webcast/)

    "audience"
  end

  EMAIL = /[\w.+-]+@[\w-]+(?:\.[\w-]+)+/

  # Text from the Archive with email addresses taken out, along with any
  # brackets or "email:" label left empty around them.
  def self.without_emails(text)
    text.to_s.gsub(EMAIL, "")
      .gsub(/\b(?:e-?mail|contact)\s*:?\s*(?=[\s)\]>]|$)/i, "")
      .gsub(/[(\[<]\s*[)\]>]/, "")
      .squish.sub(/\A[\s,;:-]+/, "").sub(/[\s,;:-]+\z/, "")
  end

  # --- Syncing ---------------------------------------------------------------

  # Copies the band's Archive collection into this table and matches anything
  # new or still unmatched. Rows an admin confirmed, hid or added by hand keep
  # their show. Emails the admins about anything the sync couldn't place, or
  # placed on a guess, this run (notify: false skips that). Returns a one-line
  # summary for the log.
  def self.sync!(items = InternetArchive.collection_items, notify: true)
    now = Time.current
    created = changed = unchanged = 0
    new_ids = []
    changed_ids = []
    no_tracks = []

    items.each do |item|
      next if item[:identifier].blank?

      recording = find_or_initialize_by(identifier: item[:identifier])
      was_new = recording.new_record?
      archive_changed = was_new || (item[:updated_at] && recording.archive_updated_at != item[:updated_at])
      recording.copy_from(item)
      if (archive_changed || recording.tracks.empty? || recording.photos.nil?) && !recording.fetch_files && recording.tracks.empty?
        no_tracks << recording
      end
      # Count only recordings whose details, tracks or photos differ from
      # what we had, before synced_at marks every row as touched.
      if was_new
        created += 1
      elsif recording.changed?
        changed += 1
        changed_ids << recording.identifier
      else
        unchanged += 1
      end
      recording.synced_at = now
      recording.save!
      new_ids << recording.id if was_new
    end

    to_check = rematch_all!(new_ids)
    mark_duplicates!
    RecordingsMailer.deliver_safely { RecordingsMailer.sync_report(to_check, no_tracks) } if notify && (to_check.any? || no_tracks.any?)

    "Archive recordings: #{items.size} in the collection, #{created} new, #{changed} changed, #{unchanged} unchanged; " +
      STATUSES.map { |status| "#{where(match_status: status).count} #{status}" }.join(", ") +
      (changed_ids.any? ? "; changed: #{changed_ids.join(", ")}" : "")
  end

  # Adds one recording an admin pasted in, such as an upload outside the
  # band's collection, and matches it like the sync would. The sync never
  # changes its show afterwards.
  def self.add_manually!(text, show: nil)
    identifier = InternetArchive.identifier_from(text)
    raise InternetArchive::Error, "That isn't an archive.org link" if identifier.nil?

    item = InternetArchive.item(identifier)
    raise InternetArchive::Error, "The Internet Archive has no item called #{identifier}" if item.nil?

    recording = find_or_initialize_by(identifier: identifier)
    recording.copy_from(item)
    recording.fetch_files
    recording.manual = true
    recording.synced_at = Time.current
    if show
      recording.show = show
      recording.match_status = "confirmed"
    else
      recording.match!
    end
    recording.save!
    mark_duplicates!
    recording
  end

  # Matches every recording the sync looks after again. Returns the ones the
  # admins should hear about: new this run or matched differently, and either
  # not placed or placed on a guess (see match_note).
  def self.rematch_all!(new_ids = [])
    to_check = []
    where(manual: false).where.not(match_status: %w[confirmed hidden]).find_each do |recording|
      recording.match!
      moved = recording.changed? || new_ids.include?(recording.id)
      to_check << recording if moved && (recording.match_status == "unmatched" || recording.match_note)
      recording.save! if recording.changed?
    end
    to_check
  end

  # Tapers sometimes upload the same show twice, as 16-bit and 24-bit FLAC.
  # Show the 16-bit one, which streams the same and loads faster.
  def self.mark_duplicates!
    where(match_status: VISIBLE_STATUSES).where.not(show_id: nil).group_by(&:show_id).each_value do |recordings|
      recordings.group_by(&:base_identifier).each_value do |group|
        keeper = group.min_by { |r| [ r.bit_depth == 16 ? 0 : 1, r.bit_depth.to_i, r.identifier ] }
        group.each do |recording|
          target = recording == keeper || group.size == 1 ? nil : keeper.id
          recording.update_columns(duplicate_of_id: target) if recording.duplicate_of_id != target
        end
      end
    end
    where.not(duplicate_of_id: nil).where.not(match_status: VISIBLE_STATUSES).update_all(duplicate_of_id: nil)
    where.not(duplicate_of_id: nil).where(show_id: nil).update_all(duplicate_of_id: nil)
  end

  def copy_from(item)
    self.title = item[:title]
    self.recorded_on = item[:recorded_on] || recorded_on
    self.venue = item[:venue]
    self.coverage = item[:coverage]
    self.source = item[:source]
    self.lineage = item[:lineage]
    self.taper = item[:taper]
    self.collection = item[:collection]
    self.archive_updated_at = item[:updated_at] || archive_updated_at
    self.kind = self.class.kind_for(identifier: identifier, source: source, lineage: lineage, title: title)
  end

  # Copies the item's track list and photos from the Archive. Keeps the old
  # ones if the Archive doesn't answer, so one bad request can't empty a
  # player; the next sync tries again.
  # Returns false when the Archive didn't answer.
  def fetch_files
    files = InternetArchive.files(identifier)
    self.tracks = files[:tracks]
    self.photos = files[:photos]
    true
  rescue InternetArchive::Error => e
    Rails.logger.warn("Couldn't get files for #{identifier}: #{e.message}")
    false
  end

  # --- Matching --------------------------------------------------------------

  # Why the sync put this recording where it did, when that was a guess or
  # it couldn't place it, for the email to the admins. Set by match!.
  attr_reader :match_note

  # Sets show and match_status from the recording date, venue and city.
  def match!
    self.show, self.match_status, @match_note = find_match
  end

  # The identifier without its bit depth: "bt2010-05-01.flac24" and
  # "bt2010-05-01.flac16" are the same show.
  def base_identifier
    identifier.downcase.split(/[._-]/).reject { |part| part.match?(/\A(flac)?(16|24)(bit)?\z/) }.join(".")
  end

  def bit_depth
    identifier.downcase.split(/[._-]/).filter_map { |part| part[/\A(?:flac)?(16|24)(?:bit)?\z/, 1] }.first&.to_i
  end

  # --- Display ---------------------------------------------------------------

  def visible?
    VISIBLE_STATUSES.include?(match_status) && duplicate_of_id.nil? && show_id.present?
  end

  # Where the show page's player streams a track from.
  def stream_url(track)
    download_url(track["file"])
  end

  # A file of the item, on the Archive.
  def download_url(file)
    path = file.to_s.split("/").map { |part| ERB::Util.url_encode(part) }.join("/")
    "https://archive.org/download/#{ERB::Util.url_encode(identifier)}/#{path}"
  end

  # Each photo's small copy for the page, and the full one to open.
  def photo_data
    photos.to_a.map do |photo|
      { thumbUrl: download_url(photo["thumb"].presence || photo["file"]), url: download_url(photo["file"]) }
    end
  end

  # What the setlist's Recording tab needs to play it (setlist/SetlistRecording.jsx).
  def player_data
    {
      id: id,
      label: tab_label,
      tracks: tracks.map { |track| { title: track["title"], length: track["length"], url: stream_url(track) } },
      embedUrl: embed_url,
      detailsUrl: details_url,
      credit: credit,
      photos: photo_data
    }
  end

  def embed_url
    "https://archive.org/embed/#{ERB::Util.url_encode(identifier)}?playlist=1&list_height=150"
  end

  def details_url
    "https://archive.org/details/#{ERB::Util.url_encode(identifier)}"
  end

  def kind_label
    { "matrix" => "Matrix", "soundboard" => "Soundboard", "audience" => "Audience", "broadcast" => "Broadcast" }.fetch(kind)
  end

  # The first name in the taper field, leaving out email addresses, which
  # some tapers give in place of a name and we don't show on the site.
  def taper_name
    taper.to_s.split(/[;,]/).map { |part| self.class.without_emails(part) }
      .find(&:present?)&.truncate(30)
  end

  def tab_label
    [ kind_label, taper_name ].compact.join(" · ")
  end

  def credit
    parts = []
    parts << "Recorded by #{taper_name}" if taper_name
    source_text = self.class.without_emails(source)
    parts << source_text.truncate(140) if source_text.present?
    parts.join(". ").presence
  end

  private

  GENERIC_VENUE_WORDS = %w[the a an and of at theater theatre club hall ballroom bar music
                           lounge room tavern cafe pub house center centre festival fest].freeze

  def find_match
    return [ nil, "unmatched", "It has no date." ] if recorded_on.nil?

    candidates = candidate_shows(recorded_on, recorded_on)
    return [ candidates.first, "auto", nil ] if candidates.size == 1

    if candidates.size > 1
      scored = candidates.map { |candidate| [ candidate, score(candidate) ] }.sort_by { |_, s| -s }
      best, best_score = scored.first
      return [ best, "auto", nil ] if best_score.positive? && best_score > scored.second.last

      tied = scored.select { |_, s| s == best_score }.map(&:first)
      if tied.map { |candidate| self.class.same_place_key(candidate) }.uniq.size == 1
        # The same show listed more than once: use the first listing.
        return [ tied.first, "auto", "That show is listed #{tied.size} times (show IDs #{tied.map(&:id).to_sentence}), " \
                                     "so it went on the first. You may want to delete the others." ]
      end

      return [ nil, "unmatched", "#{candidates.size} shows that day and nothing tells them apart: " +
                                 candidates.map { |candidate| "#{candidate.venue}, #{candidate.city} (show #{candidate.id})" }.join("; ") + "." ]
    end

    # Tapers sometimes date a show by the night it ended, after midnight.
    nearby = candidate_shows(recorded_on - 1, recorded_on + 1).select { |candidate| same_city?(candidate) }
    if nearby.any?
      return [ nearby.first, "auto", "No show on that date, so it went on the show a day away in the same city." ]
    end

    [ nil, "unmatched", "No show on that date." ]
  end

  def self.same_place_key(show)
    [ words(show.venue).sort, show.city.to_s.downcase.squish ]
  end

  def candidate_shows(from, to)
    Show.where(visible: true, festival_dupe: false)
      .where("(date BETWEEN :from AND :to) OR (enddate IS NOT NULL AND date <= :to AND enddate >= :from)", from: from, to: to)
      .order(:date, :id)
      .to_a
  end

  def score(candidate)
    points = 0
    points += 2 if venue_words.any? && (venue_words & self.class.words(candidate.venue)).any?
    points += 1 if same_city?(candidate)
    points
  end

  def same_city?(candidate)
    city = candidate.city.to_s.downcase.squish
    city.present? && [ coverage, venue, title ].compact.join(" ").downcase.include?(city)
  end

  def venue_words
    @venue_words ||= self.class.words(venue.presence || title.to_s)
  end

  def self.words(text)
    text.to_s.downcase.gsub(/[^a-z0-9 ]/, " ").split - GENERIC_VENUE_WORDS
  end
end
