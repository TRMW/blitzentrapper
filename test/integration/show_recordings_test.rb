require "test_helper"
require "minitest/mock"

class ShowRecordingsTest < ActionDispatch::IntegrationTest
  def log_in_as(login)
    user = User.new(login: login, password: "secret123")
    user.reset_persistence_token
    user.save!(validate: false)
    post "/user_session", params: { user_session: { login: login, password: "secret123" } }
  end

  def paradise
    @paradise ||= Show.create!(city: "Boston", region: "MA", venue: "Paradise Rock Club", date: Date.new(2010, 5, 1),
                               latitude: 42.35, longitude: -71.12)
  end

  def add_recording(identifier, kind: "audience", status: "auto", show: paradise, **attrs)
    ArchiveRecording.create!(identifier: identifier, show: show, kind: kind, match_status: status,
                             recorded_on: show&.date, **attrs)
  end

  def player_data
    meta = css_select("meta[name=blitzen-setlist-data-recordings]").first
    meta && JSON.parse(meta["content"])
  end

  test "a show's recording goes to the setlist widget, with its tracks to stream" do
    add_recording("bt2010-05-01", taper: "Ann Taper", source: "Schoeps > V3",
                                  tracks: [ { "file" => "bt01.mp3", "title" => "Furr", "length" => 362 } ])

    get show_path(paradise)

    assert_response :success
    assert_select ".setlist"
    assert_select "script[src*=setlist]"
    recording = player_data.sole
    assert_equal "Audience · Ann Taper", recording["label"]
    assert_equal [ { "title" => "Furr", "length" => 362, "url" => "https://archive.org/download/bt2010-05-01/bt01.mp3" } ],
                 recording["tracks"]
    assert_equal "https://archive.org/details/bt2010-05-01", recording["detailsUrl"]
    assert_match "Recorded by Ann Taper", recording["credit"]
    assert_nil recording["hideUrl"]
  end

  test "several recordings go best source first, leaving out hidden and unmatched ones" do
    add_recording("aud", kind: "audience")
    add_recording("mtx", kind: "matrix")
    add_recording("hidden-one", status: "hidden")
    add_recording("unmatched-one", status: "unmatched")

    get show_path(paradise)

    assert_equal [ "Matrix", "Audience" ], player_data.map { |recording| recording["label"] }
  end

  test "a show without recordings sends none" do
    get show_path(paradise)

    assert_nil player_data
  end

  test "the archive year flags shows with a recording, in the list and on the map" do
    add_recording("bt2010-05-01")
    Show.create!(city: "Allston", region: "MA", venue: "Great Scott", date: Date.new(2010, 5, 2),
                 latitude: 42.35, longitude: -71.13)

    get show_year_path(2010)

    assert_select ".callout", text: "recording!", count: 1
    stops = JSON.parse(css_select(".tour-map").first["data-stops"])
    assert_equal [ true, false ], stops.map { |stop| stop["recording"] }
  end

  test "only admins can add or hide recordings" do
    log_in_as("fan")
    recording = add_recording("bt2010-05-01")

    InternetArchive.stub(:item, ->(_) { flunk "non-admins must not add recordings" }) do
      post shows_recordings_path, params: { show_id: paradise.id, archive_url: "https://archive.org/details/outside-item" }
    end
    assert_redirected_to root_path

    patch hide_shows_recording_path(recording)
    assert_redirected_to root_path
    assert_equal "auto", recording.reload.match_status
  end

  test "the admin bar has no recordings admin" do
    log_in_as("Matt")

    get shows_admin_path

    assert_select ".userbar a", text: "shows"
    assert_select ".userbar a", text: "recordings", count: 0
  end

  test "an admin hides a recording and brings it back" do
    log_in_as("Matt")
    recording = add_recording("bt2010-05-01")

    patch hide_shows_recording_path(recording)
    assert_equal "hidden", recording.reload.match_status
    get show_path(paradise)
    assert_nil player_data

    patch unhide_shows_recording_path(recording)
    assert_equal "auto", recording.reload.match_status
  end

  test "an admin adds a recording to a show from its edit page" do
    log_in_as("Matt")
    found = { identifier: "outside-item", title: "Blitzen Trapper", recorded_on: paradise.date, venue: nil,
              coverage: nil, source: nil, lineage: nil, taper: "Someone", collection: "opensource_audio", updated_at: nil }

    InternetArchive.stub(:item, found) do
      InternetArchive.stub(:files, { tracks: [], photos: [] }) do
        post shows_recordings_path, params: { show_id: paradise.id, archive_url: "https://archive.org/details/outside-item" }
      end
    end

    assert_redirected_to edit_show_path(paradise)
    added = ArchiveRecording.find_by!(identifier: "outside-item")
    assert_equal paradise, added.show
    assert_equal "confirmed", added.match_status
  end

  test "adding a recording needs an archive.org link, not a bare identifier" do
    log_in_as("Matt")

    InternetArchive.stub(:item, ->(_) { flunk "a bare identifier must not be looked up" }) do
      post shows_recordings_path, params: { show_id: paradise.id, archive_url: "outside-item" }
    end

    assert_redirected_to edit_show_path(paradise)
    assert_equal "Couldn't add that recording: That isn't an archive.org link", flash[:alert]
    assert_nil ArchiveRecording.find_by(identifier: "outside-item")
  end

  test "the edit page labels each recording's kind, and how it got there unless the sync matched it" do
    log_in_as("Matt")
    add_recording("bt2010-05-01")
    add_recording("bt2010-05-01.sbd", kind: "soundboard", status: "confirmed")
    add_recording("bt2010-05-01.mtx", kind: "matrix", status: "hidden")

    get edit_show_path(paradise)

    labels = css_select("li").map { |li| li.text.squish }
    assert_includes labels, "bt2010-05-01 (audience) Hide"
    assert_includes labels, "bt2010-05-01.sbd (soundboard, added manually) Hide"
    assert_includes labels, "bt2010-05-01.mtx (matrix, hidden) Unhide"
  end
end
