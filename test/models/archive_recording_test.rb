require "test_helper"
require "minitest/mock"

class ArchiveRecordingTest < ActiveSupport::TestCase
  def show(venue, date, city: "Boston", **attrs)
    Show.create!(venue: venue, date: date, city: city, region: "MA", **attrs)
  end

  def item(identifier, date, **attrs)
    { identifier: identifier, title: "Blitzen Trapper Live at #{attrs[:venue]} on #{date}",
      recorded_on: Date.iso8601(date), venue: nil, coverage: nil, source: nil, lineage: nil,
      taper: nil, collection: "BlitzenTrapper, etree", updated_at: Time.zone.parse("#{date} 12:00") }.merge(attrs)
  end

  TRACKS = [ { "file" => "bt01.mp3", "title" => "Furr", "length" => 362 } ].freeze

  FILES = { tracks: TRACKS, photos: [] }.freeze

  def sync(*items)
    InternetArchive.stub(:files, FILES) { ArchiveRecording.sync!(items) }
  end

  def recording(identifier)
    ArchiveRecording.find_by!(identifier: identifier)
  end

  test "matches the only show on the recording's date" do
    paradise = show("Paradise Rock Club", Date.new(2010, 5, 1))
    show("Some Other Club", Date.new(2010, 5, 2))

    sync(item("bt2010-05-01", "2010-05-01", venue: "Paradise Rock Club", coverage: "Boston, MA"))

    assert_equal paradise, recording("bt2010-05-01").show
    assert_equal "auto", recording("bt2010-05-01").match_status
    assert_equal [ recording("bt2010-05-01") ], paradise.reload.visible_recordings
  end

  test "picks the show at the same venue when two shows share a date" do
    show("Doug Fir Lounge", Date.new(2008, 3, 1), city: "Portland")
    roxy = show("The Roxy", Date.new(2008, 3, 1), city: "Los Angeles")

    sync(item("bt2008-03-01", "2008-03-01", venue: "Roxy Theatre", coverage: "Los Angeles, CA"))

    assert_equal roxy, recording("bt2008-03-01").show
    assert_equal "auto", recording("bt2008-03-01").match_status
  end

  test "leaves a recording off the site when two shows share a date and nothing tells them apart" do
    show("Club One", Date.new(2008, 3, 1), city: "Portland")
    show("Club Two", Date.new(2008, 3, 1), city: "Seattle")

    sync(item("bt2008-03-01", "2008-03-01", venue: "Somewhere Else", coverage: "Denver, CO"))

    assert_nil recording("bt2008-03-01").show
    assert_equal "unmatched", recording("bt2008-03-01").match_status
  end

  test "uses the first listing when a show is listed twice" do
    first = show("House Of Blues", Date.new(2014, 3, 21))
    show("House of Blues", Date.new(2014, 3, 21))

    sync(item("bt2014-03-21", "2014-03-21", venue: "Somewhere", coverage: "Somerville, MA"))

    assert_equal first, recording("bt2014-03-21").show
    assert_equal "auto", recording("bt2014-03-21").match_status
  end

  test "matches a day of a multi-day festival" do
    festival = show("Pickathon", Date.new(2012, 8, 3), city: "Happy Valley", enddate: Date.new(2012, 8, 5))

    sync(item("bt2012-08-04", "2012-08-04", venue: "Pendarvis Farm", coverage: "Happy Valley, OR"))

    assert_equal festival, recording("bt2012-08-04").show
    assert_equal "auto", recording("bt2012-08-04").match_status
  end

  test "skips hidden shows and festival duplicates" do
    show("Hidden Hall", Date.new(2011, 1, 1), visible: false)
    show("Dupe Hall", Date.new(2011, 1, 1), festival_dupe: true)

    sync(item("bt2011-01-01", "2011-01-01"))

    assert_nil recording("bt2011-01-01").show
    assert_equal "unmatched", recording("bt2011-01-01").match_status
  end

  test "uses a show a day away in the same city" do
    nearby = show("Great Scott", Date.new(2009, 6, 1), city: "Allston")

    sync(item("bt2009-06-02", "2009-06-02", venue: "Great Scott", coverage: "Allston, MA"))

    assert_equal nearby, recording("bt2009-06-02").show
    assert_equal "auto", recording("bt2009-06-02").match_status
  end

  test "leaves a recording with no nearby show unmatched" do
    show("Great Scott", Date.new(2009, 6, 1), city: "Allston")

    sync(item("bt2009-06-02", "2009-06-02", coverage: "Chicago, IL"))

    assert_nil recording("bt2009-06-02").show
    assert_equal "unmatched", recording("bt2009-06-02").match_status
  end

  test "shows the 16-bit copy when a taper uploaded 16-bit and 24-bit versions" do
    show("Paradise Rock Club", Date.new(2010, 5, 1))

    sync(item("bt2010-05-01.flac24", "2010-05-01"), item("bt2010-05-01.flac16", "2010-05-01"))

    assert_nil recording("bt2010-05-01.flac16").duplicate_of
    assert_equal recording("bt2010-05-01.flac16"), recording("bt2010-05-01.flac24").duplicate_of
    assert_equal [ "bt2010-05-01.flac16" ], ArchiveRecording.visible.pluck(:identifier)
  end

  test "orders the player matrix, then soundboard, then audience" do
    paradise = show("Paradise Rock Club", Date.new(2010, 5, 1))

    sync(item("bt2010-05-01.aud", "2010-05-01", source: "Schoeps MK4 > V3"),
         item("bt2010-05-01.sbd", "2010-05-01", source: "Soundboard > CD-R"),
         item("bt2010-05-01.mtx", "2010-05-01", source: "Matrix of SBD and AUD"))

    assert_equal %w[matrix soundboard audience], paradise.reload.visible_recordings.map(&:kind)
  end

  test "the sync keeps an admin's confirmed, hidden and hand-added recordings" do
    wrong = show("Wrong Club", Date.new(2010, 5, 1))
    right = show("Right Club", Date.new(2010, 5, 2))
    sync(item("confirmed", "2010-05-01"), item("hidden", "2010-05-01"))
    recording("confirmed").update!(show: right, match_status: "confirmed")
    recording("hidden").update!(match_status: "hidden")
    ArchiveRecording.create!(identifier: "outside-item", show: right, match_status: "confirmed", manual: true,
                             recorded_on: Date.new(2010, 5, 1))

    sync(item("confirmed", "2010-05-01"), item("hidden", "2010-05-01"))

    assert_equal right, recording("confirmed").show
    assert_equal "confirmed", recording("confirmed").match_status
    assert_equal "hidden", recording("hidden").match_status
    assert_equal right, recording("outside-item").show
    assert_not_includes wrong.reload.visible_recordings, recording("hidden")
  end

  test "adds a recording from an archive.org link to a show" do
    magic_bag = show("The Magic Bag", Date.new(2024, 11, 3), city: "Ferndale")
    found = item("2024-11-03-21.06.15-blitzen-trapper-16", "2024-11-03", taper: "Someone")

    InternetArchive.stub(:item, ->(identifier) { identifier == found[:identifier] ? found : nil }) do
      InternetArchive.stub(:files, FILES) do
        ArchiveRecording.add_manually!("https://archive.org/details/#{found[:identifier]}", show: magic_bag)
      end
    end

    added = recording(found[:identifier])
    assert added.manual?
    assert_equal "confirmed", added.match_status
    assert_equal [ added ], magic_bag.reload.visible_recordings
  end

  test "the sync copies each recording's tracks, and only fetches them again when the item changes" do
    calls = []
    fetch = ->(identifier) { calls << identifier; FILES }
    InternetArchive.stub(:files, fetch) { ArchiveRecording.sync!([ item("bt2010", "2010-05-01") ]) }
    InternetArchive.stub(:files, fetch) { ArchiveRecording.sync!([ item("bt2010", "2010-05-01") ]) }
    newer = item("bt2010", "2010-05-01", updated_at: Time.zone.parse("2020-01-01"))
    InternetArchive.stub(:files, fetch) { ArchiveRecording.sync!([ newer ]) }

    assert_equal %w[bt2010 bt2010], calls
    assert_equal TRACKS, recording("bt2010").tracks
  end

  test "the sync's summary counts only recordings that changed" do
    sync(item("bt2010", "2010-05-01"), item("bt2011", "2011-05-01"))

    summary = sync(item("bt2010", "2010-05-01", taper: "Someone New"), item("bt2011", "2011-05-01"),
                   item("bt2012", "2012-05-01"))

    assert_match(/3 in the collection, 1 new, 1 changed, 1 unchanged;/, summary)
    assert_match(/; changed: bt2010\z/, summary)
    assert_no_match(/changed:/, sync(item("bt2010", "2010-05-01", taper: "Someone New")))
  end

  test "keeps the old tracks when the Archive doesn't answer" do
    sync(item("bt2010", "2010-05-01"))
    failing = ->(_) { raise InternetArchive::Error, "The Internet Archive returned 503" }
    newer = item("bt2010", "2010-05-01", updated_at: Time.zone.parse("2020-01-01"))

    InternetArchive.stub(:files, failing) { ArchiveRecording.sync!([ newer ]) }

    assert_equal TRACKS, recording("bt2010").tracks
  end

  test "streams each track from the Archive's download links" do
    recording = ArchiveRecording.new(identifier: "bt2010.flac16", kind: "audience",
                                     tracks: [ { "file" => "disc 1/bt01.mp3", "title" => "Furr", "length" => 362 } ])

    assert_equal [ { title: "Furr", length: 362, url: "https://archive.org/download/bt2010.flac16/disc%201/bt01.mp3" } ],
                 recording.player_data[:tracks]
  end

  test "reads the files once for a recording synced before photos were kept" do
    sync(item("bt2010", "2010-05-01"))
    recording("bt2010").update_columns(photos: nil)
    photos = [ { "file" => "stage.JPG", "thumb" => "stage_thumb.jpg" } ]

    InternetArchive.stub(:files, { tracks: TRACKS, photos: photos }) { ArchiveRecording.sync!([ item("bt2010", "2010-05-01") ]) }

    assert_equal photos, recording("bt2010").photos
  end

  test "sends each photo's thumbnail and full image to the player" do
    recording = ArchiveRecording.new(identifier: "bt2024", kind: "audience", tracks: [],
                                     photos: [ { "file" => "shots/stage 1.JPG", "thumb" => "shots/stage 1_thumb.jpg" },
                                               { "file" => "crowd.png", "thumb" => nil } ])

    assert_equal [ { thumbUrl: "https://archive.org/download/bt2024/shots/stage%201_thumb.jpg",
                     url: "https://archive.org/download/bt2024/shots/stage%201.JPG" },
                   { thumbUrl: "https://archive.org/download/bt2024/crowd.png",
                     url: "https://archive.org/download/bt2024/crowd.png" } ],
                 recording.player_data[:photos]
  end

  test "a recording without photos sends none" do
    assert_equal [], ArchiveRecording.new(identifier: "bt2010", kind: "audience").player_data[:photos]
  end

  test "builds the embed and details links from the identifier" do
    recording = ArchiveRecording.new(identifier: "bt2010-05-01.flac16")

    assert_equal "https://archive.org/embed/bt2010-05-01.flac16?playlist=1&list_height=150", recording.embed_url
    assert_equal "https://archive.org/details/bt2010-05-01.flac16", recording.details_url
  end

  test "tells source kinds apart" do
    assert_equal "matrix", ArchiveRecording.kind_for(identifier: "bt2010.mtx.flac16")
    assert_equal "soundboard", ArchiveRecording.kind_for(identifier: "bt2010", source: "SBD > DAT")
    assert_equal "broadcast", ArchiveRecording.kind_for(identifier: "bt2010", source: "KEXP FM broadcast")
    assert_equal "audience", ArchiveRecording.kind_for(identifier: "bt2010", source: "Schoeps MK4 > V3",
                                                       title: "Live at the Boarding House")
  end
  test "labels and credits leave out email addresses" do
    recording = ArchiveRecording.new(identifier: "bt2009-07-18.mtx", kind: "matrix",
                                     taper: "rbryant@gmail.com", source: "Schoeps MK4 > matrix (contact: tapes@example.com)")
    assert_nil recording.taper_name
    assert_equal "Matrix", recording.tab_label
    assert_equal "Schoeps MK4 > matrix", recording.credit

    recording.taper = "Rob Bryant <rbryant@gmail.com>; Ann"
    assert_equal "Rob Bryant", recording.taper_name
    assert_equal "Matrix · Rob Bryant", recording.tab_label

    recording.taper = "rbryant@gmail.com, Ann"
    assert_equal "Ann", recording.taper_name
  end
end
