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
            "collection" => [ "BlitzenTrapper", "etree", "fav-somefan" ], "oai_updatedate" => [ "2011-01-01T00:00:00Z", "2012-01-01T00:00:00Z" ] }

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

  test "lists the photos the uploader added, with the Archive's thumbnails" do
    folder = "Blitzen Trapper 2024-11-03 FLAC"
    files = [
      { "name" => "XNKI6003.JPG", "format" => "JPEG", "source" => "original" },
      { "name" => "XNKI6003_thumb.jpg", "format" => "JPEG Thumb", "source" => "derivative", "original" => "XNKI6003.JPG" },
      { "name" => "MXYA4698.JPG", "format" => "JPEG", "source" => "original" },
      { "name" => "MXYA4698_thumb.jpg", "format" => "JPEG Thumb", "source" => "derivative", "original" => "MXYA4698.JPG" },
      { "name" => "poster.png", "format" => "PNG", "source" => "original" },
      { "name" => "__ia_thumb.jpg", "format" => "Item Tile", "source" => "original" },
      { "name" => "#{folder}/bt01.png", "format" => "PNG", "source" => "derivative" },
      { "name" => "#{folder}/bt01_spectrogram.png", "format" => "Spectrogram", "source" => "derivative" },
      { "name" => "#{folder}/bt01.flac", "format" => "Flac", "source" => "original" }
    ]

    assert_equal [
      { "file" => "MXYA4698.JPG", "thumb" => "MXYA4698_thumb.jpg" },
      { "file" => "XNKI6003.JPG", "thumb" => "XNKI6003_thumb.jpg" },
      { "file" => "poster.png", "thumb" => nil }
    ], InternetArchive.send(:photos_from, files)
  end

  test "an item with no photos has none" do
    assert_equal [], InternetArchive.send(:photos_from, [ { "name" => "__ia_thumb.jpg", "format" => "Item Tile", "source" => "original" } ])
    assert_equal [], InternetArchive.send(:photos_from, nil)
  end

  test "names the creator as the taper when there's no taper, unless it's the band" do
    doc = { "identifier" => "x", "creator" => "Philip Thiry" }
    assert_equal "Philip Thiry", InternetArchive.send(:normalize, doc)[:taper]

    assert_nil InternetArchive.send(:normalize, doc.merge("creator" => "Blitzen Trapper"))[:taper]
    assert_equal "Ann", InternetArchive.send(:normalize, doc.merge("taper" => "Ann"))[:taper]
  end
end
