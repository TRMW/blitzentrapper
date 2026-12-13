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
    vars = SiteDesign::COLORS.keys.map { |field| "--#{field.to_s.dasherize}: #{design.setting(field)};" }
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
end
