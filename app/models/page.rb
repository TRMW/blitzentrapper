# A page built in the Puck editor (/admin/pages): /home, /contact, or a page
# an admin added at /<slug>. `data` is Puck's JSON: root props (title,
# layout, showTitle) and the tree of blocks in "content", which PagesHelper
# renders with the partials in app/views/pages/blocks.
#
# /home and /contact always exist: until an admin publishes one, it shows
# the band site's version from PageDefaults.
class Page < ActiveRecord::Base
  BUILT_IN = { "home" => "Home", "contact" => "Contact" }.freeze
  SLUG = /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/
  MAX_DATA_BYTES = 1.megabyte

  validates :slug, presence: true, uniqueness: true, length: { maximum: 60 },
    format: { with: SLUG, message: "can only have lowercase letters, numbers and dashes" }
  validate :slug_is_free, on: :create
  validate :data_is_puck_data

  scope :custom, -> { where.not(slug: BUILT_IN.keys) }

  # The saved page, or a built-in page's default (unsaved), or nil.
  def self.for(slug)
    find_by(slug: slug) || (new(slug: slug, data: PageDefaults.for(slug)) if BUILT_IN.key?(slug))
  end

  # Whether a request path is a custom page (the route's constraint).
  def self.custom_path?(path)
    slug = path.to_s.delete_prefix("/")
    slug.match?(SLUG) && !BUILT_IN.key?(slug) && exists?(slug: slug)
  end

  # Pages for the admin list: the built-in ones first (saved or not), then the rest.
  def self.for_admin
    BUILT_IN.keys.map { |slug| self.for(slug) } + custom.order(:slug).to_a
  end

  # A short description of what a publish changed, for the request's log
  # line: "added Image; edited Text x2; moved blocks; page settings".
  # Blocks are matched by their Puck id; a change inside a block's nested
  # blocks counts as an edit to it.
  def self.describe_changes(before, after)
    before = JSON.parse(before.to_json)
    after = JSON.parse(after.to_json)
    old_blocks = Array(before["content"]).index_by { |block| block.dig("props", "id") }
    new_blocks = Array(after["content"]).index_by { |block| block.dig("props", "id") }
    kept = new_blocks.keys & old_blocks.keys
    changes = {
      "added" => new_blocks.values_at(*(new_blocks.keys - old_blocks.keys)),
      "removed" => old_blocks.values_at(*(old_blocks.keys - new_blocks.keys)),
      "edited" => new_blocks.values_at(*kept.reject { |id| new_blocks[id] == old_blocks[id] })
    }.filter_map do |verb, blocks|
      next if blocks.empty?

      "#{verb} " + blocks.map { |block| block["type"] }.tally.map { |type, count| count > 1 ? "#{type} x#{count}" : type }.join(", ")
    end
    changes << "moved blocks" if (old_blocks.keys & kept) != (new_blocks.keys & kept)
    changes << "page settings" if before["root"] != after["root"]
    changes.join("; ").presence || "no changes"
  end

  def built_in?
    BUILT_IN.key?(slug)
  end

  def path
    "/#{slug}"
  end

  def root_props
    data.is_a?(Hash) ? (data.dig("root", "props") || {}) : {}
  end

  def title
    root_props["title"].presence || BUILT_IN[slug] || slug.to_s.titleize
  end

  def full_width?
    root_props["layout"] == "full"
  end

  def show_title?
    root_props["showTitle"] != false
  end

  def blocks
    data.is_a?(Hash) ? Array(data["content"]) : []
  end

  private

    # A custom page can't take a path the site already uses (/shows, /forum…).
    def slug_is_free
      return if built_in? || slug.blank? || !slug.match?(SLUG)

      route = Rails.application.routes.recognize_path("/#{slug}", method: :get)
      errors.add(:slug, "is already used by the site (/#{slug})") unless route[:controller] == "application" && route[:action] == "not_found"
    rescue ActionController::RoutingError
      nil
    end

    def data_is_puck_data
      unless data.is_a?(Hash) && data["content"].is_a?(Array) && (data["root"].nil? || data["root"].is_a?(Hash))
        return errors.add(:data, "isn't page editor data")
      end
      errors.add(:data, "is too big") if data.to_json.bytesize > MAX_DATA_BYTES
    end
end
