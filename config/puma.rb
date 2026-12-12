# macOS crashes forked workers in development, so run one process there.
default_workers = ENV.fetch("RACK_ENV", "development") == "development" ? 0 : 2
workers Integer(ENV["WEB_CONCURRENCY"] || default_workers)
threads_count = Integer(ENV["RAILS_MAX_THREADS"] || 5)
threads threads_count, threads_count

preload_app!

rackup      DefaultRackup if defined?(DefaultRackup)
port        ENV["PORT"]     || 3000
environment ENV["RACK_ENV"] || "development"

before_worker_boot do
  ActiveRecord::Base.establish_connection
end
