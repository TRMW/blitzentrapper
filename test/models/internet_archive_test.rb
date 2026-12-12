require "test_helper"

class InternetArchiveTest < ActiveSupport::TestCase
  test "reads an identifier from a details, embed or download link" do
    assert_equal "bt2010-05-01.flac16", InternetArchive.identifier_from("https://archive.org/details/bt2010-05-01.flac16")
    assert_equal "bt2010", InternetArchive.identifier_from("http://www.archive.org/embed/bt2010?playlist=1")
    assert_equal "bt2010", InternetArchive.identifier_from("  https://archive.org/download/bt2010/track01.mp3 ")
  end

  test "rejects anything that isn't an identifier" do
    assert_nil InternetArchive.identifier_from("https://example.com/details/x?y")
    assert_nil InternetArchive.identifier_from("../etc/passwd")
    assert_nil InternetArchive.identifier_from("")
    assert_nil InternetArchive.identifier_from("bt2010")
    assert_nil InternetArchive.identifier_from("https://archive.org.example.com/details/bt2010")
    assert_raises(InternetArchive::Error) { InternetArchive.item("bad/identifier") }
  end

  test "turns a search result into a recording's fields" do
    doc = { "identifier" => "bt2010", "title" => "Blitzen Trapper", "date" => "2010-05-01T00:00:00Z",
            "venue" => "Paradise", "coverage" => "Boston, MA", "taper" => [ "Ann", "Bob" ],
            "collection" => [ "BlitzenTrapper", "etree" ], "oai_updatedate" => [ "2011-01-01T00:00:00Z", "2012-01-01T00:00:00Z" ] }

    fields = InternetArchive.send(:normalize, doc)

    assert_equal Date.new(2010, 5, 1), fields[:recorded_on]
    assert_equal "Ann; Bob", fields[:taper]
    assert_equal "BlitzenTrapper, etree", fields[:collection]
    assert_equal Time.utc(2012, 1, 1), fields[:updated_at]
  end

  test "lists an item's MP3s in track order, preferring the VBR ones" do
    files = [
      { "name" => "bt02.mp3", "format" => "VBR MP3", "title" => "Furr", "track" => "02", "length" => "06:02" },
      { "name" => "bt01.mp3", "format" => "VBR MP3", "title" => "Intro", "track" => "1/25", "length" => "38.4" },
      { "name" => "bt01_64kb.mp3", "format" => "64Kbps MP3", "title" => "Intro", "track" => "01" },
      { "name" => "bt01.flac", "format" => "Flac", "title" => "Intro", "track" => "01" },
      { "name" => "bt03.mp3", "format" => "VBR MP3" }
    ]

    tracks = InternetArchive.send(:tracks_from, files)

    assert_equal [
      { "file" => "bt01.mp3", "title" => "Intro", "length" => 38 },
      { "file" => "bt02.mp3", "title" => "Furr", "length" => 362 },
      { "file" => "bt03.mp3", "title" => "bt03", "length" => nil }
    ], tracks
  end

  test "an item with no MP3s has no tracks" do
    assert_equal [], InternetArchive.send(:tracks_from, [ { "name" => "bt.flac", "format" => "Flac" } ])
    assert_equal [], InternetArchive.send(:tracks_from, nil)
  end
end
