require_relative "../../lib/cloudflare_proxy"
require_relative "../../lib/not_found_counter"

Rails.application.configure do
  # Settings specified here will take precedence over those in config/application.rb.

  # Code is not reloaded between requests.
  config.cache_classes = true

  # Eager load code on boot. This eager loads most of Rails and
  # your application in memory, allowing both threaded web servers
  # and those relying on copy on write to perform better.
  # Rake tasks automatically ignore this option for performance.
  config.eager_load = true

  # Full error reports are disabled and caching is turned on.
  config.consider_all_requests_local       = false
  config.action_controller.perform_caching = true

  # Ensures that a master key has been made available in either ENV["RAILS_MASTER_KEY"]
  # or in config/master.key. This key is used to decrypt credentials (and other encrypted files).
  # config.require_master_key = true

  # Disable serving static files from the `/public` folder by default since
  # Apache or NGINX already handles this.
  config.public_file_server.enabled = ENV["RAILS_SERVE_STATIC_FILES"].present?

  # Compress JavaScripts and CSS.
  config.assets.js_compressor = :terser
  # config.assets.css_compressor = :sass

  # Do not fallback to assets pipeline if a precompiled asset is missed.
  config.assets.compile = false

  # `config.assets.precompile` and `config.assets.version` have moved to config/initializers/assets.rb

  # Enable serving of images, stylesheets, and JavaScripts from an asset server.
  # config.action_controller.asset_host = 'http://assets.example.com'

  # Specifies the header that your server uses for sending files.
  # config.action_dispatch.x_sendfile_header = 'X-Sendfile' # for Apache
  # config.action_dispatch.x_sendfile_header = 'X-Accel-Redirect' # for NGINX

  # Store uploaded files on Amazon in production
  config.active_storage.service = :amazon

  # Mount Action Cable outside main process or domain
  # config.action_cable.mount_path = nil
  # config.action_cable.url = 'wss://example.com/cable'
  # config.action_cable.allowed_request_origins = [ 'http://example.com', /http:\/\/example.*/ ]

  # Force all access to the app over SSL, use Strict-Transport-Security, and use secure cookies.
  # config.force_ssl = true

  # Use the second-to-lowest log level to ensure availability of diagnostic information
  # when problems arise.
  config.log_level = :info

  # Prepend all log lines with the following tags.
  config.log_tags = [ :request_id ]

  # In-process memory cache. Sufficient for Tumblr API response caching.
  # For shared/persistent caching, add Railway Redis and switch to :redis_cache_store.
  config.cache_store = :memory_store

  # Use a real queuing backend for Active Job (and separate queues per environment)
  # config.active_job.queue_adapter     = :resque
  # config.active_job.queue_name_prefix = "blitzen_#{Rails.env}"

  config.action_mailer.perform_caching = false

  # Outgoing email (password resets). Railway blocks SMTP below the Pro plan,
  # so production sends through Resend's API when RESEND_API_KEY is set (see
  # config/initializers/resend.rb). SMTP_* settings are kept for hosts that
  # allow SMTP. Email features stay hidden until a provider and MAIL_FROM
  # are set; see ApplicationMailer.configured?.
  config.action_mailer.default_url_options = {
    host: ENV.fetch("APP_HOST", "forum.blitzentrapper.net"),
    protocol: "https"
  }
  if ENV["SMTP_ADDRESS"].present?
    config.action_mailer.delivery_method = :smtp
    config.action_mailer.raise_delivery_errors = true
    config.action_mailer.smtp_settings = {
      address: ENV["SMTP_ADDRESS"],
      port: ENV.fetch("SMTP_PORT", 587).to_i,
      user_name: ENV["SMTP_USERNAME"],
      password: ENV["SMTP_PASSWORD"],
      authentication: :plain,
      enable_starttls_auto: true,
      open_timeout: 5,
      read_timeout: 5
    }
  end

  # Ignore bad email addresses and do not raise email delivery errors.
  # Set this to true and configure the email server for immediate delivery to raise delivery errors.
  # config.action_mailer.raise_delivery_errors = false

  # Enable locale fallbacks for I18n (makes lookups for any locale fall back to
  # the I18n.default_locale when a translation cannot be found).
  config.i18n.fallbacks = true

  # Send deprecation notices to registered listeners.
  config.active_support.deprecation = :notify

  # Use default logging formatter so that PID and timestamp are not suppressed.
  config.log_formatter = ::Logger::Formatter.new

  # Use a different logger for distributed setups.
  # require 'syslog/logger'
  # config.logger = ActiveSupport::TaggedLogging.new(Syslog::Logger.new 'app-name')

  if ENV["RAILS_LOG_TO_STDOUT"].present?
    logger           = ActiveSupport::Logger.new(STDOUT)
    logger.formatter = config.log_formatter
    config.logger    = ActiveSupport::TaggedLogging.new(logger)
  end

  # Do not dump schema after migrations.
  config.active_record.dump_schema_after_migration = false

  # More concise logging so Papertrail doesn't choke
  config.lograge.enabled = true
  # Since Rails 7 the request payload always carries a status, so Lograge no
  # longer adds error='Class: message' for requests that raised (404s from
  # RecordNotFound included). Add it back; the daily error triage reads it.
  # Also log who made the request and what an admin's save changed
  # (ApplicationController#append_info_to_payload), quoted since logins can
  # have spaces.
  config.lograge.custom_options = lambda do |event|
    options = event.payload.slice(:user, :edit).transform_values(&:to_json)
    exception = event.payload[:exception]
    options[:error] = "#{exception[0]}: #{exception[1]}" if exception
    options
  end

  config.middleware.use CloudflareProxy

  # Counts 404s for the traffic dashboard. Outside ShowExceptions so it sees
  # the final status of requests that raised RecordNotFound or hit no route.
  config.middleware.insert_before ActionDispatch::ShowExceptions, NotFoundCounter

  # When a request times out, Rack::Timeout raises inside whatever the thread
  # was doing, which can leave database connections checked out forever. Once
  # all of a worker's pooled connections leak, every request it serves fails
  # with ActiveRecord::ConnectionTimeoutError. term_on_timeout sends the worker
  # SIGTERM after a timeout so Puma replaces it with a fresh one. Set
  # RACK_TIMEOUT_TERM_ON_TIMEOUT=0 to turn this off; the other RACK_TIMEOUT_*
  # variables (e.g. the 15s service timeout) still apply as before.
  config.middleware.insert_after(
    ActionDispatch::RequestId, Rack::Timeout,
    term_on_timeout: Integer(ENV.fetch("RACK_TIMEOUT_TERM_ON_TIMEOUT", 1))
  )
end
