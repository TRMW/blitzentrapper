# Nightly Bandsintown sync. Production runs this from the `bandsintown-sync`
# Railway cron service (start command `bin/rails update_shows update_recordings`),
# on the schedule in BANDSINTOWN_SYNC_SCHEDULE. Sentry gets a check-in on each
# run, so a run that fails or never happens raises an alert.
desc "Fetch shows from Bandsintown"
task update_shows: :environment do
  puts CronMonitor.new("bandsintown-sync").run { Show.get_shows }
end
