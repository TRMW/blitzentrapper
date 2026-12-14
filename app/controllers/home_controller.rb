class HomeController < ApplicationController
  rescue_from Net::HTTPBadResponse, with: :redirect_to_forum
  rescue_from SocketError, with: :redirect_to_forum
  rescue_from Errno::ETIMEDOUT, with: :redirect_to_forum
  rescue_from OpenURI::HTTPError, with: :redirect_to_forum

  # /home: a landing page in the style of the band's main site. Its content
  # is edited with the rest of the site design at /admin/design.
  def index
    @shows = Show.today_forward.limit(3)
  end

  # /contact: tiles of text and images, edited at /admin/design.
  def about
  end

  def presale
    redirect_to "/american-goldwing-promo"
  end

  def stream_auth
    if request.post?
      if /\A([^@\s]+)@((?:[-a-z0-9]+\.)+[a-z]{2,})\Z/i.match(params[:email])
        redirect_to "/vh3yT4zx?key=aZ6jklasX89aUc45", notice: "Authorization successful!"
      else
        flash[:alert] = "Authorization failed!"
      end
    end
  end

  def vh3yT4zx
    if flash.blank?
      flash[:alert] = "Authorization failed!"
      redirect_to :home
    end
  end
end
