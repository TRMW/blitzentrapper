Blitzen::Application.routes.draw do
  root to: "topics#index"

  # These are essentially static pages, so routing them through
  # HomeController to avoid having to create empty controllers for each
  get "contact" => "home#contact", :as => :contact
  get "about" => redirect("/contact"), :as => :about
  get "videos" => "home#videos", :as => :videos

  get "login" => "user_sessions#new", :as => :login
  get "logout" => "user_sessions#destroy", :as => :logout
  get "signup" => "users#new", :as => :signup
  get "account" => "users#edit", :as => :account

  get "blog/page/:page" => "blog#page", :as => :page, :page => /\d{1,4}/
  get "blog/posts/:id" => "blog#show", :as => :blogpost, :id => /\d{9,20}/
  get "blog"=> redirect("/")

  get "admin/traffic" => "traffic#index", :as => :traffic
  get "admin/design" => "site_designs#edit", :as => :edit_site_design
  patch "admin/design" => "site_designs#update", :as => :site_design
  delete "admin/design" => "site_designs#destroy"
  # The page editor (PagesController).
  get "admin/pages" => "pages#index", :as => :admin_pages
  post "admin/pages" => "pages#create"
  post "admin/pages/uploads" => "pages#upload", :as => :admin_page_uploads
  get "admin/pages/:slug/edit" => "pages#edit", :as => :edit_admin_page
  patch "admin/pages/:slug" => "pages#update", :as => :admin_page
  post "admin/pages/:slug/preview" => "pages#preview", :as => :preview_admin_page
  delete "admin/pages/:slug" => "pages#destroy"
  get "admin/moderation" => "moderation#index", :as => :moderation
  post "admin/moderation/:id/approve" => "moderation#approve", :as => :approve_held_post
  post "admin/moderation/:id/reject" => "moderation#reject", :as => :reject_held_post
  post "page_views" => "page_views#create", :as => :page_views
  get "admin/shows" => "shows#admin", :as => :shows_admin
  get "shows/admin" => redirect("/admin/shows")
  get "shows/archive" => "shows#archive_index", :as => :archive_index
  get "shows/archive/:year" => "shows#year", :as => :show_year
  get "shows/archive/:year/setlistfm" => "shows#year_setlistfm", :as => :show_year_setlistfm
  post "shows/search" => "shows#search"
  get "shows/:id/setlistfm" => "shows#setlistfm", :as => :show_setlistfm
  get "shows/edit_setlist/:id" => "shows#edit_setlist", :as => :edit_setlist
  get "shows/cancel_setlist/:id" => "shows#cancel_setlist", :as => :cancel_setlist
  post "shows/refresh" => "shows#refresh"
  # Internet Archive recordings, for admins (Shows::RecordingsController).
  post "admin/shows/recordings" => "shows/recordings#create", :as => :shows_recordings
  patch "admin/shows/recordings/:id/hide" => "shows/recordings#hide", :as => :hide_shows_recording
  patch "admin/shows/recordings/:id/unhide" => "shows/recordings#unhide", :as => :unhide_shows_recording

  get "forum/page/:page" => "topics#index"
  post "forum/search" => "topics#search"
  get "forum/search(/:query)" => "topics#search"

  get "facebook-accounts" => "home#facebook_accounts", :as => :facebook_accounts
  get "users/facebook-login" => redirect("/facebook-accounts")
  get "users/facebook-callback" => redirect("/facebook-accounts")

  resources :topics, path: "forum"
  resources :shows
  resources :songs
  resources :records
  resources :posts
  resources :users, except: :index do
    post "password_link", on: :member
  end
  resource :user_session
  resources :password_resets, only: %i[new create edit update]

  # redirects
  get "tour-promo" => redirect("/shows")
  get "tour-presale" => redirect("/shows")
  get "stream-auth" => redirect("/")
  get "vh3yT4zx" => redirect("/")
  get "american-goldwing-presale" => redirect("/store")
  get "american-goldwing-promo" => redirect("/store")
  get "home" => "home#index", :as => :home
  get "tree" => "home#tree"
  get "blitzen-trapper-massacre" => "home#massacre"

  # legacy URLs
  get "index.php" => redirect("/")
  get "forum.php" => redirect("/forum")
  get "forum/index.php" => redirect("/forum")
  get "topic.php" => "topics#redirect_by_id"
  get "profile.php" => "users#redirect_by_id"
  get "rss.php" => redirect("/posts.atom")

  get "topic/:id" => redirect("/forum/%{id}")
  get "rss/topic/:id" => redirect("/forum/%{id}")
  get "profile/:id" => redirect("/users/%{id}")

  get "rexx.html" => redirect("/records")
  get "tour.html" => redirect("/shows")
  get "about.html" => redirect("/contact")
  get "contact.html" => redirect("/contact")
  get "list.html" => redirect("/")
  get "photos.html" => redirect("/")
  get "vids.html" => redirect("/videos")

  # this breaks localstorage asset urls
  # get '*not_found' => 'application#not_found'

  # but this doesn't, as copied from here:
  # https://github.com/rails/rails/issues/31228#issuecomment-352900551
  # Rails 6-era image URLs signed with keys we no longer have.
  # See LegacyActiveStorageController.
  legacy_id = /#{LegacyActiveStorageController::LEGACY_PREFIX}[^\/]*/
  get "rails/active_storage/representations/:signed_blob_id/:variation_key/*filename" => "legacy_active_storage#representation",
    constraints: { signed_blob_id: legacy_id, variation_key: legacy_id }, format: false
  get "rails/active_storage/blobs/:signed_blob_id/*filename" => "legacy_active_storage#blob",
    constraints: { signed_blob_id: legacy_id }, format: false

  # Pages admins added in the page editor, at /<slug>.
  get ":slug" => "pages#show", :as => :custom_page, :format => false,
    :constraints => lambda { |req| Page.custom_path?(req.path) }

  get "*not_found", to: "application#not_found", constraints: lambda { |req|
    req.path.exclude? "rails/active_storage"
  }

  # The priority is based upon order of creation:
  # first created -> highest priority.

  # Sample of regular route:
  #   get 'products/:id' => 'catalog#view'
  # Keep in mind you can assign values other than :controller and :action

  # Sample of named route:
  #   get 'products/:id/purchase' => 'catalog#purchase', :as => :purchase
  # This route can be invoked with purchase_url(:id => product.id)

  # Sample resource route (maps HTTP verbs to controller actions automatically):
  #   resources :products

  # Sample resource route with options:
  #   resources :products do
  #     member do
  #       get 'short'
  #       post 'toggle'
  #     end
  #
  #     collection do
  #       get 'sold'
  #     end
  #   end

  # Sample resource route with sub-resources:
  #   resources :products do
  #     resources :comments, :sales
  #     resource :seller
  #   end

  # Sample resource route with more complex sub-resources
  #   resources :products do
  #     resources :comments
  #     resources :sales do
  #       get 'recent', :on => :collection
  #     end
  #   end

  # Sample resource route within a namespace:
  #   namespace :admin do
  #     # Directs /admin/products/* to Admin::ProductsController
  #     # (app/controllers/admin/products_controller.rb)
  #     resources :products
  #   end

  # You can have the root of your site routed with "root"
  # just remember to delete public/index.html.
  # root :to => "welcome#index"

  # See how all your routes lay out with "rake routes"

  # This is a legacy wild controller route that's not recommended for RESTful applications.
  # Note: This route will make all actions in every controller accessible via GET requests.
  # get ':controller(/:action(/:id(.:format)))'
end
