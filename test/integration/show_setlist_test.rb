require "test_helper"

# The show page mounts the React setlist widget (app/javascript/setlist.jsx),
# which saves with a JSON PUT shaped like the ones below.
class ShowSetlistTest < ActionDispatch::IntegrationTest
  setup do
    @show = Show.create!(city: "Portland", venue: "Crystal Ballroom", date: Date.new(2024, 5, 4))
    @furr = Song.create!(title: "Furr")
  end

  test "past show page loads the setlist bundle and its data" do
    get show_path(@show)

    assert_response :success
    assert_select "script[src*='setlist'][defer]"
    data = JSON.parse(css_select("meta[name='blitzen-setlist-data-show']").first["content"])
    ids = data["setlistings"].map { |s| s["id"] }
    assert_equal 25, ids.uniq.size
    assert ids.all? { |id| id.start_with?("temp_") }, "blank slots need temp ids"
  end

  test "show page loads the setlist's songs in one query" do
    songs = %w[Furr Saturday\ Nite Black\ River\ Killer].map { |title| Song.find_or_create_by!(title: title) }
    songs.each_with_index { |song, i| @show.setlistings.create!(song: song, position: i + 1) }

    song_queries = 0
    count = ->(*, payload) { song_queries += 1 if payload[:sql].match?(/FROM "songs" WHERE "songs"."id"/) }
    ActiveSupport::Notifications.subscribed(count, "sql.active_record") { get show_path(@show) }

    assert_response :success
    data = JSON.parse(css_select("meta[name='blitzen-setlist-data-show']").first["content"])
    assert_equal songs.map(&:title), data["setlistings"].first(3).map { |s| s["song"]["title"] }
    assert_operator song_queries, :<=, 1
  end

  test "saving from the editor keeps filled slots and drops untouched blanks" do
    log_in_as("fan")
    save_setlist(encore: 1, setlistings: [
      { id: "temp_1", position: "1", song_id: @furr.id },
      { id: "temp_2", position: "2", song_id: nil, song: { title: "Brand New Song" } },
      { id: "temp_3", position: "3", song_id: nil }
    ])

    assert_equal "true", response.parsed_body["status"]
    @show.reload
    assert_equal [ "Furr", "Brand New Song" ], @show.setlistings.map { |s| s.song.title }
    assert_equal 1, @show.encore
  end

  test "a typed-in title that matches an existing song reuses it" do
    log_in_as("fan")
    assert_no_difference -> { Song.count } do
      save_setlist(encore: 1, setlistings: [
        { id: "temp_1", position: "1", song_id: nil, song: { title: "  furr " } }
      ])
    end

    assert_equal [ @furr ], @show.reload.setlistings.map(&:song)
  end

  test "new songs are saved with tidied titles" do
    log_in_as("fan")
    save_setlist(encore: 1, setlistings: [
      { id: "temp_1", position: "1", song_id: nil, song: { title: " Brand  New Song " } }
    ])

    assert_equal "Brand New Song", @show.reload.setlistings.first.song.title
  end

  test "a typed-in track on a record reuses the existing song" do
    record = Record.create!(title: "Furr")
    tracklisting = assert_no_difference -> { Song.count } do
      record.tracklistings.create!(track_number: 1, song_attributes: { "title" => "FURR" })
    end

    assert_equal @furr, tracklisting.song
  end

  test "visitors who aren't signed in can't change a setlist" do
    save_setlist(encore: 0, setlistings: [ { id: "temp_1", position: "1", song_id: @furr.id } ])

    assert_response :unauthorized
    assert_empty @show.reload.setlistings
  end

  test "signed-in fans can only change the setlist, not the show" do
    log_in_as("fan")
    save_setlist(venue: "Somewhere Else", encore: 0, setlistings: [])

    assert_equal "Crystal Ballroom", @show.reload.venue
  end

  test "admins can change the show" do
    log_in_as("Matt")
    put show_path(@show), params: { show: { venue: "Doug Fir" } }

    assert_redirected_to show_path(@show)
    assert_equal "Doug Fir", @show.reload.venue
  end

  test "only admins can create shows" do
    log_in_as("fan")
    assert_no_difference -> { Show.count } do
      post shows_path, params: { show: { city: "Portland", venue: "Doug Fir", date: "2024-06-01" } }
    end
    assert_redirected_to root_path
  end

  test "a member's setlist emails the admins" do
    with_admin_email("mod@example.com") do
      log_in_as("fan")
      perform_enqueued_jobs do
        save_setlist(encore: 1, setlistings: [ { id: "temp_1", position: "1", song_id: @furr.id } ])
      end
      mail = ActionMailer::Base.deliveries.last
      assert_equal "New setlist from fan: Crystal Ballroom, Portland (May 4, 2024)", mail.subject
      assert_includes mail.body.to_s, "1. Furr"

      # Saving it again unchanged sends nothing.
      setlisting = @show.reload.setlistings.first
      assert_no_enqueued_emails do
        save_setlist(encore: 1, setlistings: [ { id: setlisting.id, position: "1", song_id: @furr.id } ])
      end
    end
  end

  test "admins aren't emailed about their own setlists" do
    with_admin_email("matt@example.com") do
      log_in_as("Matt", email: "matt@example.com")
      assert_no_enqueued_emails do
        save_setlist(encore: 1, setlistings: [ { id: "temp_1", position: "1", song_id: @furr.id } ])
      end
      assert_equal 1, @show.reload.setlistings.count
    end
  end

  private

  def with_admin_email(address)
    saved = ENV["ADMIN_EMAIL"]
    ENV["ADMIN_EMAIL"] = address
    yield
  ensure
    ENV["ADMIN_EMAIL"] = saved
  end

  def save_setlist(attrs)
    put show_path(@show), as: :json, xhr: true, params: { show: attrs }
  end

  def log_in_as(login, email: nil)
    user = User.new(login: login, email: email, password: "secret123")
    user.reset_persistence_token
    user.save!(validate: false)
    post "/user_session", params: { user_session: { login: login, password: "secret123" } }
  end
end
