# Nightly Internet Archive sync, run after update_shows in the same Railway
# cron service so new shows can be matched. It checks in to the same Sentry
# monitor, `bandsintown-sync`, because Sentry's plan includes only one cron
# monitor. A failed show sync stops the run before this one, and this one's
# check-in comes last, so the monitor goes red when either sync fails.
# A failed run also emails the admins.
desc "Copy Blitzen Trapper recordings from the Internet Archive and match them to shows"
task update_recordings: :environment do
  puts CronMonitor.new("bandsintown-sync").run { ArchiveRecording.sync! }
rescue StandardError => e
  RecordingsMailer.deliver_safely { RecordingsMailer.sync_failed(e) }
  raise
end

namespace :recordings do
  # Shows how the matcher would sort the collection, without saving anything.
  desc "Dry run: match Internet Archive recordings to shows and print the counts"
  task dry_run: :environment do
    items = InternetArchive.collection_items
    rows = Hash.new { |hash, key| hash[key] = [] }

    ArchiveRecording.transaction do
      ArchiveRecording.sync!(items, notify: false)
      ArchiveRecording.order(:recorded_on, :identifier).each do |recording|
        status = recording.duplicate_of_id ? "duplicate" : recording.match_status
        show = recording.show
        rows[status] << [ recording.recorded_on, recording.identifier,
                          show && "#{show.date} #{show.venue}, #{show.city}" ].compact.join("  ")
      end
      raise ActiveRecord::Rollback
    end

    puts "#{items.size} items in the collection"
    rows.sort.each { |status, lines| puts "#{status}: #{lines.size}" }
    rows.except("auto").sort.each do |status, lines|
      puts "", "#{status}:"
      lines.each { |line| puts "  #{line}" }
    end
  end
end
