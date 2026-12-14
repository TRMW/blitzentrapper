# The admin-editable site design (SiteDesign) in views and the layout.
module SiteDesignHelper
  def site_design
    @site_design ||= SiteDesign.current
  end

  # An uploaded image (scaled down when it's huge), or the built-in one.
  def design_image_url(name)
    file = site_design.public_send(name)
    return image_url(SiteDesign::IMAGES.fetch(name).last) unless file.attached? && file.blob.persisted?

    if file.variable? && file.content_type != "image/gif"
      url_for(file.variant(resize: "2400x2400>"))
    else
      url_for(file)
    end
  end

  # The design's colors, fonts and background as CSS custom properties, which
  # the stylesheets use.
  def site_design_style_tag
    design = site_design
    vars = SiteDesign::ALL_COLORS.keys.map { |field| "--#{field.to_s.dasherize}: #{design.setting(field)};" }
    vars += SiteDesign::STYLE_CHOICES.keys.flat_map { |field| design.style_vars(field).map { |name, value| "--#{name}: #{value};" } }
    vars += SiteDesign::FONT_FIELDS.keys.map { |field| "--#{field.to_s.dasherize}: #{design.font_stack(field)};" }
    vars << "--background-image: url(\"#{design_image_url(:background_image)}\");"
    content_tag(:style, ":root { #{vars.join(" ")} }".html_safe, id: "site-design")
  end

  def site_design_custom_css_tag
    css = site_design.safe_custom_css
    content_tag(:style, css.html_safe, id: "site-design-custom") if css.present?
  end

  # Admin-entered rich-ish text (a few safe tags; blank lines make paragraphs).
  def design_text(field)
    simple_format(site_design.setting(field))
  end

  # What the design page's live preview needs to know: the font list and
  # the built-in and current images.
  def design_preview_config
    {
      fonts: SiteDesign::FONTS,
      choices: SiteDesign::STYLE_CHOICES.transform_values { |choice| choice[:options] },
      fontsUrl: "https://fonts.googleapis.com/css2",
      images: SiteDesign::IMAGES.to_h do |name, (_label, default)|
        [ name, { default: image_url(default), current: design_image_url(name) } ]
      end
    }
  end

  # A contact tile's image: its upload, else its built-in image, else nil.
  def contact_tile_image_url(tile)
    if tile.image.attached? && tile.image.blob.persisted?
      tile.image.variable? && tile.image.content_type != "image/gif" ? url_for(tile.image.variant(resize: "1600x1600>")) : url_for(tile.image)
    elsif tile.default_image.present?
      image_url(tile.default_image)
    end
  end

  def contact_tile_style(tile)
    styles = []
    styles << "--tile-background: #{tile.background_color}" if tile.background_color.to_s.match?(SiteDesign::HEX_COLOR)
    styles << "--tile-color: #{tile.text_color}" if tile.text_color.to_s.match?(SiteDesign::HEX_COLOR)
    styles << "text-align: #{tile.text_align}" if ContactTile::ALIGNMENTS.key?(tile.text_align)
    styles.join("; ")
  end
end
