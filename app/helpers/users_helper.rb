module UsersHelper
  AVATAR_SIZES = { tiny: 30, default: 115 }.freeze
  DEFAULT_AVATAR = "avatars/btdefault.gif"
  DEFAULT_AVATAR_DIMENSIONS = { width: 115, height: 105 }.freeze

  def user_tagline
  tagline = []
    tagline << (@user.occupation? ? content_tag(:strong, @user.occupation) : "Trapping")
    tagline << "in " + content_tag(:strong, @user.location) if @user.location?
    tagline << "posting " if @user.occupation?
    tagline << "since " + content_tag(:strong, @user.created_at.strftime("%B %Y"))
    tagline.join(" ")
  end

  # Every avatar gets width and height attributes, so the browser reserves its
  # box before the image loads and the page doesn't jump when it arrives.
  def avatar_image(user, avatar_size = nil)
    if user.new_record?
      return image_tag(DEFAULT_AVATAR, class: "avatar-image", **DEFAULT_AVATAR_DIMENSIONS)
    end

    avatar_class = avatar_size == :tiny ? "avatar-image avatar-image--tiny" : "avatar-image"
    box = AVATAR_SIZES[avatar_size == :tiny ? :tiny : :default]

    if user.fbid?
      # Facebook profile pictures are square.
      if avatar_size == :tiny
        link_to image_tag("https://graph.facebook.com/#{user.fbid}/picture", class: avatar_class, width: box, height: box), user_path(user)
      else
        link_to image_tag("https://graph.facebook.com/#{user.fbid}/picture?type=large", class: avatar_class, width: box, height: box), user_path(user)
      end
    else
      if user.avatar.attached?
        begin
          image_path = user.avatar.variant(resize: "#{box}x#{box}")
          dimensions = avatar_dimensions(user.avatar.blob, box)
        rescue ActiveStorage::InvariableError
          # Some old Paperclip attachments (BMPs, animated GIFs) seem to barf when
          # generating variants, so fall back to unresized
          image_path = user.avatar
          dimensions = avatar_dimensions(user.avatar.blob)
        end
        link_to image_tag(image_path, class: avatar_class, **dimensions.to_h), user_path(user)
      else
        link_to image_tag(DEFAULT_AVATAR, class: avatar_class, **DEFAULT_AVATAR_DIMENSIONS), user_path(user)
      end
    end
  end

  private
    # The size of the image the browser will get, from the blob's analyzed
    # width and height. A "115x115" resize scales the image to fit that box,
    # keeping its aspect ratio (ImageMagick enlarges small images too). Returns
    # nil when the blob hasn't been analyzed yet, and queues the analysis so
    # the next page view has the size.
    def avatar_dimensions(blob, box = nil)
      width, height = blob.metadata.values_at("width", "height").map(&:to_i)

      unless width.positive? && height.positive?
        blob.analyze_later unless blob.analyzed?
        return nil
      end

      if box
        scale = [ box.to_f / width, box.to_f / height ].min
        width = [ (width * scale).round, 1 ].max
        height = [ (height * scale).round, 1 ].max
      end

      { width: width, height: height }
    end
end
