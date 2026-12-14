# A tile on the /contact page: a block of text or an image, laid out in the
# grid that SiteDesign's contact_* settings describe. Edited with the rest of
# the site design at /admin/design.
class ContactTile < ActiveRecord::Base
  KINDS = { "text" => "Text", "image" => "Image" }.freeze
  ALIGNMENTS = { "left" => "Left", "center" => "Center", "right" => "Right" }.freeze
  IMAGE_FITS = { "cover" => "Fill the tile (crop)", "contain" => "Fit inside the tile" }.freeze
  # Built-in images a tile can use without an upload.
  DEFAULT_IMAGES = %w[design/contact-logo.jpg design/contact-peaches.jpg].freeze

  belongs_to :site_design
  has_one_attached :image

  attribute :remove_image, :boolean, default: false

  validates :kind, inclusion: { in: KINDS.keys }
  validates :text_align, inclusion: { in: ALIGNMENTS.keys }, allow_blank: true
  validates :image_fit, inclusion: { in: IMAGE_FITS.keys }, allow_blank: true
  validates :default_image, inclusion: { in: DEFAULT_IMAGES }, allow_blank: true
  validates :background_color, :text_color, format: { with: SiteDesign::HEX_COLOR, message: "must be a hex color like #ff8800" },
    allow_blank: true
  validates :link_url, format: { with: %r{\A(https?://|/|mailto:)}i, message: "must start with https://, / or mailto:" },
    allow_blank: true
  validate :image_is_an_image

  before_validation :normalize_colors
  before_save :drop_image, if: :remove_image

  def text?
    kind == "text"
  end

  def image?
    kind == "image"
  end

  private

    def normalize_colors
      self.background_color = background_color.strip.downcase if background_color
      self.text_color = text_color.strip.downcase if text_color
    end

    def drop_image
      image.purge_later if image.attached?
      self.default_image = nil
    end

    def image_is_an_image
      return unless image.attached? && image.blob.new_record?

      errors.add(:image, "must be a PNG, JPEG, GIF or WebP image") unless SiteDesign::IMAGE_TYPES.include?(image.blob.content_type)
      errors.add(:image, "must be smaller than 10 MB") if image.blob.byte_size > SiteDesign::MAX_IMAGE_SIZE
    end
end
