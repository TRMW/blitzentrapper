# Sentry Crons check-ins for a nightly job, sent only when Sentry is set up.
# A run that fails, or never starts, raises an alert in Sentry.
#
#   CronMonitor.new("bandsintown-sync").run { Show.get_shows }
class CronMonitor
  DEFAULT_SCHEDULE = "0 10 * * *".freeze # 2 AM Pacific (PST)

  def initialize(slug, max_runtime: 10)
    @slug = slug
    @max_runtime = max_runtime
  end

  def run
    start
    result = yield
    finish(:ok)
    result
  rescue StandardError
    finish(:error)
    raise
  end

  def start
    return unless enabled?

    @check_in_id = Sentry.capture_check_in(@slug, :in_progress, monitor_config: monitor_config)
  end

  def finish(status)
    return unless enabled?

    Sentry.capture_check_in(@slug, status, check_in_id: @check_in_id, monitor_config: monitor_config)
  end

  private

  def enabled?
    defined?(Sentry) && Sentry.initialized?
  end

  # Both nightly jobs run in the bandsintown-sync cron service, so they share
  # its schedule.
  def monitor_config
    schedule = ENV.fetch("BANDSINTOWN_SYNC_SCHEDULE", DEFAULT_SCHEDULE)
    Sentry::Cron::MonitorConfig.from_crontab(schedule, checkin_margin: 30, max_runtime: @max_runtime)
  end
end
