# Renders Page data (the Puck editor's JSON) with the partials in
# app/views/pages/blocks. The editor draws the same blocks in React
# (app/javascript/pages/config.jsx): keep the markup of each in step.
module PagesHelper
  BLOCK_TYPES = %w[Section Columns Grid Box Heading Text Button Image Logo Video MusicPlayer UpcomingShows Spacer Divider].freeze

  # Allowed values of each choice (app/javascript/pages/options.js), the first
  # being the default.
  CHOICES = {
    align: %w[left center right],
    valign: %w[start center end],
    space: %w[none small medium large],
    width: %w[normal narrow wide full],
    size: %w[large small medium huge],
    text_size: %w[normal small large],
    weight: %w[regular light bold],
    font: %w[heading body],
    min_height: %w[none short medium tall screen],
    panel: %w[none dark light],
    columns: %w[1-1 2-1 1-2 1-1-1 1-1-1-1],
    grid_gap: %w[lines none small large],
    button: %w[filled outlined boxed nav link],
    fit: %w[natural cover contain],
    player: %w[compact large],
    frame: %w[accent none],
    level: %w[h2 h1 h3]
  }.freeze

  RICH_TEXT_TAGS = %w[p br strong b em i u s a ul ol li h2 h3 h4 blockquote code pre hr span].freeze
  RICH_TEXT_ATTRIBUTES = %w[href style target rel].freeze

  def render_page(page)
    render "pages/page", page: page
  end

  def render_page_blocks(blocks)
    safe_join(Array(blocks).filter_map { |block| render_page_block(block) })
  end

  def render_page_block(block)
    return unless block.is_a?(Hash) && BLOCK_TYPES.include?(block["type"])

    props = block["props"].is_a?(Hash) ? block["props"] : {}
    render "pages/blocks/#{block["type"].underscore}", props: props
  end

  # A value from CHOICES[kind], or its default.
  def pb_choice(value, kind)
    options = CHOICES.fetch(kind)
    options.include?(value.to_s) ? value.to_s : options.first
  end

  def pb_yes?(value)
    value == true || value == "true"
  end

  def pb_color(value)
    value.to_s.strip.downcase if value.to_s.strip.match?(SiteDesign::HEX_COLOR)
  end

  # Links: http(s), on-site, mailto: and tel: only.
  def pb_url(value)
    url = value.to_s.strip
    url if url.match?(%r{\A(https?://|/(?!/)|mailto:|tel:)}i)
  end

  # An image: a built-in one ("builtin:<file>" in app/assets/images/design),
  # an upload (an on-site path) or an http(s) link.
  def page_image_url(value)
    src = value.to_s.strip
    if src.start_with?("builtin:")
      file = src.delete_prefix("builtin:")
      image_url("design/#{file}") if file.match?(/\A[\w-]+\.(jpe?g|png|gif|webp)\z/)
    elsif src.match?(%r{\A(https?://|/(?!/))}i)
      src
    end
  end

  # "--a: b; c: d" from the pairs whose values are present.
  def pb_style(pairs)
    pairs.filter_map { |name, value| "#{name}: #{value}" if value.present? }.join("; ").presence
  end

  def pb_css_url(url)
    "url(\"#{url.delete("\"\\\n")}\")" if url
  end

  def page_rich_text(html)
    sanitize(html.to_s, tags: RICH_TEXT_TAGS, attributes: RICH_TEXT_ATTRIBUTES)
  end

  def page_youtube_id(url)
    url.to_s[%r{(?:youtube\.com/(?:watch\?(?:.*&)?v=|embed/|shorts/)|youtu\.be/)([\w-]{11})}, 1]
  end

  def page_spotify_src(url)
    match = url.to_s.match(%r{open\.spotify\.com/(?:embed/)?(track|album|playlist|artist|episode)/(\w+)})
    "https://open.spotify.com/embed/#{match[1]}/#{match[2]}" if match
  end

  def page_upcoming_shows(count)
    limit = count.to_i.clamp(1, 20)
    @page_upcoming_shows ||= Show.today_forward.limit(20).to_a
    @page_upcoming_shows.first(limit)
  end

  def page_show_city(show)
    [ show.city, show.region.presence || show.country ].compact_blank.join(", ")
  end

  # The built-in images the editor can show ("builtin:<file>" => URL).
  def page_builtin_images
    Dir.children(Rails.root.join("app/assets/images/design")).sort.to_h { |file| [ file, image_url("design/#{file}") ] }
  end
end
