require "test_helper"
require "minitest/mock"

class RecordingsMailerTest < ActionMailer::TestCase
  def show(venue, date, city: "Boston", **attrs)
    Show.create!(venue: venue, date: date, city: city, region: "MA", **attrs)
  end

  def item(identifier, date, **attrs)
    { identifier: identifier, title: "Blitzen Trapper Live on #{date}", recorded_on: Date.iso8601(date),
      venue: nil, coverage: nil, source: nil, lineage: nil, taper: nil, collection: "BlitzenTrapper",
      updated_at: Time.zone.parse("#{date} 12:00") }.merge(attrs)
  end

  def sync(*items, tracks: [ { "file" => "bt01.mp3", "title" => "Furr", "length" => 362 } ])
    InternetArchive.stub(:files, { tracks: tracks, photos: [] }) { ArchiveRecording.sync!(items) }
  end

  def with_admin_email(&block)
    ENV["ADMIN_EMAIL"] = "admin@example.com"
    block.call
  ensure
    ENV.delete("ADMIN_EMAIL")
  end

  test "the sync emails once about recordings it couldn't place or placed on a guess" do
    with_admin_email do
      first = show("House Of Blues", Date.new(2014, 3, 21))
      show("House of Blues", Date.new(2014, 3, 21))
      show("Paradise", Date.new(2010, 5, 1))

      assert_emails 1 do
        sync(item("bt2014-03-21", "2014-03-21"), item("bt2009-01-01", "2009-01-01"), item("bt2010-05-01", "2010-05-01"))
      end

      mail = ActionMailer::Base.deliveries.last
      assert_equal [ "admin@example.com" ], mail.to
      assert_equal "Recordings sync: 2 recordings to check", mail.subject
      body = mail.body.to_s
      assert_match "NOT ON THE SITE", body
      assert_match "No show on that date.", body
      assert_match "https://archive.org/details/bt2009-01-01", body
      assert_match "ON THE SITE, ON A GUESS", body
      assert_match "listed 2 times", body
      assert_match "/shows/#{first.id}/edit", body
      assert_no_match "bt2010-05-01", body

      assert_no_emails do
        sync(item("bt2014-03-21", "2014-03-21"), item("bt2009-01-01", "2009-01-01"), item("bt2010-05-01", "2010-05-01"))
      end
    end
  end

  test "the sync emails about a new recording with no track list" do
    with_admin_email do
      show("Paradise", Date.new(2010, 5, 1))

      InternetArchive.stub(:files, ->(_) { raise InternetArchive::Error, "503" }) do
        assert_emails(1) { ArchiveRecording.sync!([ item("bt2010-05-01", "2010-05-01") ]) }
      end

      assert_match "NO TRACKS", ActionMailer::Base.deliveries.last.body.to_s
    end
  end

  test "nothing is sent without ADMIN_EMAIL" do
    assert_no_emails { sync(item("bt2009-01-01", "2009-01-01")) }
  end

  test "a failed sync emails the admins" do
    with_admin_email do
      mail = RecordingsMailer.sync_failed(InternetArchive::Error.new("The Internet Archive returned 503"))

      assert_equal "Recordings sync failed", mail.subject
      assert_match "returned 503", mail.body.to_s
    end
  end
end
