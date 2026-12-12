# frozen_string_literal: true

# Tells the admins (ADMIN_EMAIL, as for AdminMailer) what the nightly Internet Archive sync
# couldn't sort out by itself: recordings it couldn't place on a show, or
# placed on a guess, and runs that failed. This takes the place of a review
# queue; the admins fix things from a show's edit page.
class RecordingsMailer < ApplicationMailer
  # Sends the mail, if admin email is set up, without letting a mail problem
  # stop the sync.
  def self.deliver_safely
    return unless AdminMailer.enabled?

    yield.deliver_now
  rescue StandardError => e
    Rails.error.report(e, handled: true)
    Rails.logger.warn("Couldn't send the recordings email: #{e.message}")
  end

  # to_check: recordings with a match_note (or unmatched); no_tracks:
  # recordings the Archive gave no track list for.
  def sync_report(to_check, no_tracks)
    @unplaced = to_check.reject(&:show)
    @guessed = to_check.select(&:show)
    @no_tracks = no_tracks
    count = (to_check + no_tracks).map(&:identifier).uniq.size
    mail to: AdminMailer.recipients,
         subject: "Recordings sync: #{count} #{count == 1 ? 'recording' : 'recordings'} to check"
  end

  def sync_failed(error)
    @error = error
    mail to: AdminMailer.recipients, subject: "Recordings sync failed"
  end
end
