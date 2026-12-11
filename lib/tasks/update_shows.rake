# Nightly Bandsintown sync. Production runs this from the `bandsintown-sync`
# Railway cron service (start command `bin/rails update_shows`), on the
# schedule in BANDSINTOWN_SYNC_SCHEDULE. Sentry gets a check-in on each run,
# so a run that fails or never happens raises an alert.
desc "Fetch shows from Bandsintown"
task update_shows: :environment do
  monitor = BandsintownSyncMonitor.new
  monitor.start
  puts Show.get_shows
  monitor.finish(:ok)
rescue StandardError
  monitor&.finish(:error)
  raise
end

# Sentry Crons check-ins, sent only when Sentry is set up.
class BandsintownSyncMonitor
  SLUG = "bandsintown-sync".freeze
  DEFAULT_SCHEDULE = "0 10 * * *".freeze # 2 AM Pacific (PST)

  def start
    return unless enabled?

    @check_in_id = Sentry.capture_check_in(SLUG, :in_progress,
                                           monitor_config: monitor_config)
  end

  def finish(status)
    return unless enabled?

    Sentry.capture_check_in(SLUG, status, check_in_id: @check_in_id,
                                          monitor_config: monitor_config)
  end

  private

  def enabled?
    defined?(Sentry) && Sentry.initialized?
  end

  def monitor_config
    schedule = ENV.fetch("BANDSINTOWN_SYNC_SCHEDULE", DEFAULT_SCHEDULE)
    Sentry::Cron::MonitorConfig.from_crontab(schedule, checkin_margin: 30,
                                                       max_runtime: 10)
  end
end
