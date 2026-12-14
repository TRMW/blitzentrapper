# Admins change the site's look (SiteDesign) at /admin/design.
class SiteDesignsController < ApplicationController
  skip_after_action :count_page_view
  before_action :require_admin

  def edit
    @design = SiteDesign.current
  end

  def update
    @design = SiteDesign.current
    @design.assign_attributes(design_params)
    remove_images
    if @design.save
      redirect_to edit_site_design_path, notice: "Saved the site design."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  # Clears every setting and upload, back to the built-in design.
  def destroy
    SiteDesign.destroy_all
    redirect_to edit_site_design_path, notice: "Reset the site design to the defaults."
  end

  CONTACT_TILE_FIELDS = %i[id _destroy position kind heading body background_color text_color text_align wide
                         image_fit link_url default_image image remove_image].freeze

  private

    def design_params
      params.fetch(:site_design, {}).permit(*SiteDesign::DEFAULTS.keys, *SiteDesign::IMAGES.keys, :contact_tiles_customized,
                                            contact_tiles_attributes: CONTACT_TILE_FIELDS).tap do |attrs|
        # A setting left at its default is saved blank, so it follows the
        # default if that changes later.
        SiteDesign::DEFAULTS.each do |field, default|
          attrs[field] = nil if attrs.key?(field) && same_text?(attrs[field], default)
        end
        # An empty file field means "keep the current image".
        SiteDesign::IMAGES.each_key { |name| attrs.delete(name) if attrs[name].blank? }
        attrs[:contact_tiles_attributes]&.each_value { |tile| tile.delete(:image) if tile[:image].blank? }
      end
    end

    def same_text?(value, default)
      value.to_s.gsub("\r\n", "\n").strip.casecmp?(default.to_s.strip)
    end

    def remove_images
      Array(params[:remove_images]).each do |name|
        next unless SiteDesign::IMAGES.key?(name.to_sym)

        @design.public_send(name).purge_later if @design.persisted?
      end
    end
end
