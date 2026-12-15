# Admins change the site's look (SiteDesign) at /admin/design.
class SiteDesignsController < ApplicationController
  skip_after_action :count_page_view
  before_action :require_admin

  def edit
    @design = SiteDesign.current
  end

  def update
    @design = SiteDesign.current
    attrs = design_params
    @design.assign_attributes(attrs)
    removed = remove_images
    if @design.save
      changed = @design.saved_changes.keys - %w[id created_at updated_at] + attrs.keys.select { |name| SiteDesign::IMAGES.key?(name.to_sym) } +
        removed.map { |name| "#{name} removed" }
      @edit_summary = changed.uniq.join(", ").presence || "no changes"
      redirect_to edit_site_design_path, notice: "Saved the site design."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  # Clears every setting and upload, back to the built-in design.
  def destroy
    SiteDesign.destroy_all
    @edit_summary = "reset to the defaults"
    redirect_to edit_site_design_path, notice: "Reset the site design to the defaults."
  end

  private

    def design_params
      params.fetch(:site_design, {}).permit(*SiteDesign::DEFAULTS.keys, *SiteDesign::IMAGES.keys).tap do |attrs|
        # A setting left at its default is saved blank, so it follows the
        # default if that changes later.
        SiteDesign::DEFAULTS.each do |field, default|
          attrs[field] = nil if attrs.key?(field) && same_text?(attrs[field], default)
        end
        # An empty file field means "keep the current image".
        SiteDesign::IMAGES.each_key { |name| attrs.delete(name) if attrs[name].blank? }
      end
    end

    def same_text?(value, default)
      value.to_s.gsub("\r\n", "\n").strip.casecmp?(default.to_s.strip)
    end

    # Returns the names of the images it removed.
    def remove_images
      Array(params[:remove_images]).select do |name|
        next false unless SiteDesign::IMAGES.key?(name.to_sym) && @design.persisted? && @design.public_send(name).attached?

        @design.public_send(name).purge_later
        true
      end
    end
end
