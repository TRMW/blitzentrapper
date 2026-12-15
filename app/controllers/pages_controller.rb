# Pages built in the page editor (Page). Admins list, add and edit them at
# /admin/pages; a custom page is shown at /<slug> (show). /home and /contact
# are shown by HomeController.
class PagesController < ApplicationController
  skip_after_action :count_page_view, except: :show
  before_action :require_admin, except: :show
  before_action :find_page, only: %i[edit update preview destroy]

  # The templates that show the built-in pages (HomeController).
  PREVIEW_TEMPLATES = { "home" => "home/index", "contact" => "home/contact" }.freeze

  def show
    @page = Page.custom.find_by!(slug: params[:slug])
  end

  def index
    @pages = Page.for_admin
    @new_page = Page.new
  end

  def create
    title = params.dig(:page, :title).to_s.strip
    @new_page = Page.new(slug: params.dig(:page, :slug).to_s.strip.downcase.presence || title.parameterize,
                         data: { "root" => { "props" => { "title" => title.presence || "New page", "layout" => "panel", "showTitle" => true } },
                                 "content" => [] })
    if @new_page.save
      @edit_summary = "added the page"
      redirect_to edit_admin_page_path(@new_page.slug)
    else
      @pages = Page.for_admin
      render :index, status: :unprocessable_entity
    end
  end

  def edit
    render layout: "page_editor"
  end

  # The editor publishes with JSON: { data: <Puck data> }.
  def update
    before = @page.data
    @page.data = params.require(:data).permit!.to_h
    if @page.save
      @edit_summary = Page.describe_changes(before, @page.data)
      render json: { ok: true }
    else
      render json: { error: @page.errors.full_messages.to_sentence }, status: :unprocessable_entity
    end
  end

  # The editor's Preview button: the page as it would look with the editor's
  # unsaved data (a form field holding its JSON), rendered like the real
  # page, with the site's header and nav. Nothing is saved.
  def preview
    @page.data = JSON.parse(params[:data].to_s)
    @page.validate
    if @page.errors[:data].any?
      return render plain: "Can't preview this page: #{@page.errors.full_messages_for(:data).to_sentence}.", status: :unprocessable_entity
    end

    response.headers["X-Robots-Tag"] = "noindex"
    @page_preview = true
    template = PREVIEW_TEMPLATES.fetch(@page.slug, "pages/show")
    @body_class = "body--#{template.tr("/", "-")}"
    render template
  rescue JSON::ParserError
    render plain: "Can't preview this page: its data isn't JSON.", status: :unprocessable_entity
  end

  # Deletes a custom page, or puts a built-in one back to the band site's version.
  def destroy
    @page.destroy if @page.persisted?
    @edit_summary = @page.built_in? ? "put back the built-in page" : "deleted the page"
    notice = @page.built_in? ? "Put #{@page.path} back to the built-in page." : "Deleted #{@page.path}."
    redirect_to admin_pages_path, notice: notice
  end

  # An image for a block, uploaded from the editor. Returns its URL.
  def upload
    file = params[:file]
    unless file.respond_to?(:content_type) && SiteDesign::IMAGE_TYPES.include?(file.content_type)
      return render json: { error: "Upload a PNG, JPEG, GIF or WebP image." }, status: :unprocessable_entity
    end
    if file.size > SiteDesign::MAX_IMAGE_SIZE
      return render json: { error: "Images must be smaller than 10 MB." }, status: :unprocessable_entity
    end

    blob = ActiveStorage::Blob.create_and_upload!(io: file, filename: file.original_filename, content_type: file.content_type)
    render json: { url: rails_blob_path(blob, only_path: true) }
  end

  private

    def find_page
      @page = Page.for(params[:slug]) || Page.custom.find_by!(slug: params[:slug])
    end
end
