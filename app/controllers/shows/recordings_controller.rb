# Admin tools for Internet Archive recordings (see ArchiveRecording), used
# from a show's edit page: add one by hand, and hide or bring back a
# recording. The nightly sync emails the admins about anything it couldn't
# place (RecordingsMailer).
class Shows::RecordingsController < ApplicationController
  before_action :require_admin
  before_action :find_recording, only: [ :hide, :unhide ]

  # Adds one archive.org item, by its link, to the show whose edit
  # page the form is on.
  def create
    show = Show.find(params[:show_id])
    recording = ArchiveRecording.add_manually!(params[:archive_url], show: show)
    redirect_to edit_show_path(show), notice: "Added #{recording.identifier} to #{show.venue}, #{show.date}."
  rescue InternetArchive::Error, ActiveRecord::RecordInvalid => e
    redirect_to edit_show_path(show), alert: "Couldn't add that recording: #{e.message}"
  end

  def hide
    @recording.update!(match_status: "hidden", duplicate_of_id: nil)
    ArchiveRecording.mark_duplicates!
    redirect_back fallback_location: fallback_path, notice: "Hid #{@recording.identifier}."
  end

  # Brings a hidden recording back: to its show if an admin added it there,
  # otherwise through the matcher again.
  def unhide
    if @recording.manual? && @recording.show
      @recording.match_status = "confirmed"
    else
      @recording.match!
    end
    @recording.save!
    ArchiveRecording.mark_duplicates!
    redirect_back fallback_location: fallback_path, notice: "#{@recording.identifier} is back (#{@recording.match_status})."
  end

  private

  def find_recording
    @recording = ArchiveRecording.find(params[:id])
  end

  def fallback_path
    @recording.show ? edit_show_path(@recording.show) : shows_admin_path
  end
end
