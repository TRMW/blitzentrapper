# The built-in pages' content (Page::BUILT_IN) until an admin publishes
# their own: the band's Wix site (www.blitzentrapper.net) home and Contact
# pages, as page editor blocks. Images that ship with the site are
# "builtin:<file>" in app/assets/images/design.
module PageDefaults
  module_function

  def for(slug)
    case slug
    when "home" then home
    when "contact" then contact
    end
  end

  def home
    ids = Ids.new
    {
      "root" => { "props" => { "title" => "Blitzen Trapper", "layout" => "full", "showTitle" => false } },
      "content" => [
        ids.block("Section", "backgroundImage" => "builtin:background.jpg", "panel" => "dark", "width" => "normal",
                  "padding" => "large", "minHeight" => "screen", "align" => "left", "textColor" => "#ffffff",
                  "content" => [
                    ids.block("Logo", "maxWidth" => 380, "align" => "center"),
                    ids.block("Columns", "layout" => "1-1", "gap" => "medium", "valign" => "end",
                              "column1" => [
                                ids.block("Button", "label" => "NEW FULL LENGTH ALBUM OUT NOW!?!", "style" => "boxed", "align" => "left",
                                          "url" => "https://open.spotify.com/album/7z0CJIBil6dgvYnodD6G8W", "newTab" => false),
                                ids.block("Text", "size" => "normal", "italic" => true, "bold" => false, "align" => "left", "color" => "",
                                          "text" => "<p>New Album out on all platforms! You can stream the latest single “Planetarium” now, " \
                                                    "watch the video below...</p><p>CD, standard black and 2nd edition turquoise vinyl are " \
                                                    "available now on @Bandcamp and the <a href=\"https://ffm.to/100sof1000smillionsofbillions\">Yep Roc</a> store.</p>")
                              ],
                              "column2" => [
                                ids.block("Video", "url" => "https://www.youtube.com/watch?v=gdID2O35M8w", "frame" => "accent")
                              ],
                              "column3" => [], "column4" => [])
                  ]),
        ids.block("Section", "backgroundColor" => "#000000", "backgroundImage" => "builtin:feature-background.jpg", "panel" => "none",
                  "width" => "narrow", "padding" => "large", "minHeight" => "none", "align" => "left", "textColor" => "#ffffff",
                  "content" => [
                    ids.block("Columns", "layout" => "1-2", "gap" => "large", "valign" => "center",
                              "column1" => [
                                ids.block("Heading", "text" => "New Full Length Album=>=>", "level" => "h2", "size" => "large", "font" => "heading",
                                          "weight" => "light", "italic" => true, "align" => "center", "color" => ""),
                                ids.block("MusicPlayer", "url" => "https://open.spotify.com/track/4Ks73actcqVURztJs04h9s", "size" => "compact"),
                                ids.block("Text", "size" => "small", "italic" => true, "bold" => true, "align" => "left", "color" => "#0057e1",
                                          "text" => "<p><strong>Planetarium:</strong><br>\"A love song at heart, it tracks my journey through " \
                                                    "therapy and beyond. Growing comfortable with impermanence and emptiness, the endless flow " \
                                                    "that surrounds us...\"</p>")
                              ],
                              "column2" => [
                                ids.block("Image", "src" => "builtin:feature.jpg", "alt" => "100s of 1000s, Millions of Billions album cover",
                                          "url" => "https://ffm.to/100sof1000smillionsofbillions", "fit" => "natural", "maxWidth" => nil, "align" => "center")
                              ],
                              "column3" => [], "column4" => [])
                  ]),
        ids.block("Section", "backgroundColor" => "#ffffff", "backgroundImage" => "", "panel" => "none", "width" => "narrow",
                  "padding" => "medium", "minHeight" => "none", "align" => "center", "textColor" => "#242323",
                  "content" => [
                    ids.block("UpcomingShows", "heading" => "Upcoming shows", "count" => 3, "showAllLink" => true)
                  ])
      ]
    }
  end

  def contact
    ids = Ids.new
    tile_text = { "backgroundColor" => "#a3d9f6", "textColor" => "#0057e1", "align" => "center", "valign" => "center",
                  "padding" => "medium", "wide" => false }
    tile_image = { "backgroundColor" => "#e8e6e6", "textColor" => "", "align" => "center", "valign" => "center",
                   "padding" => "none", "wide" => false }
    heading = { "level" => "h2", "size" => "small", "font" => "body", "weight" => "bold", "italic" => false, "align" => "center", "color" => "" }
    text = { "size" => "normal", "italic" => false, "bold" => false, "align" => "center", "color" => "" }
    {
      "root" => { "props" => { "title" => "Contact", "layout" => "panel", "showTitle" => true } },
      "content" => [
        ids.block("Grid", "columns" => 2, "gap" => "lines", "lineColor" => "#333333", "cellHeight" => "medium",
                  "items" => [
                    ids.block("Box", tile_image.merge("content" => [
                      ids.block("Image", "src" => "builtin:contact-logo.jpg", "alt" => "Blitzen Trapper", "url" => "", "fit" => "cover",
                                "maxWidth" => nil, "align" => "center")
                    ])),
                    ids.block("Box", tile_text.merge("content" => [
                      ids.block("Heading", heading.merge("text" => "Management")),
                      ids.block("Text", text.merge("text" => "<p>Brady Brock<br><a href=\"mailto:bradyandrewbrock@gmail.com\">bradyandrewbrock@gmail.com</a></p>"))
                    ])),
                    ids.block("Box", tile_text.merge("content" => [
                      ids.block("Heading", heading.merge("text" => "Booking")),
                      ids.block("Text", text.merge("text" => "<p>Peter Loomis,<br>New Frontier<br>615-321-6152<br>" \
                                                             "<a href=\"mailto:Peter@newfrontiertouring.com\">Peter@newfrontiertouring.com</a></p>"))
                    ])),
                    ids.block("Box", tile_image.merge("content" => [
                      ids.block("Image", "src" => "builtin:contact-peaches.jpg", "alt" => "", "url" => "", "fit" => "cover",
                                "maxWidth" => nil, "align" => "center")
                    ]))
                  ])
      ]
    }
  end

  # Puck wants a unique id on every block.
  class Ids
    def initialize
      @count = 0
    end

    def block(type, props)
      @count += 1
      { "type" => type, "props" => { "id" => "#{type}-default-#{@count}" }.merge(props) }
    end
  end
end
