require "test_helper"

class TrafficTest < ActionDispatch::IntegrationTest
  BROWSER = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36".freeze

  test "counts a browser without an Accept-Language header as a hidden bot" do
    get "/", headers: { "User-Agent" => BROWSER }

    assert_equal 1, count("agent", "Hidden bot (no browser headers)", Date.current)
    assert_equal 0, count("source", "Direct", Date.current)
  end

  test "counts a click within the site only when it carries the session cookie" do
    # Every page sets the session cookie through the CSRF meta tag, which is
    # only rendered when forgery protection is on (it's off in tests).
    ActionController::Base.allow_forgery_protection = true
    headers = { "User-Agent" => BROWSER, "Accept-Language" => "en-US" }
    get "/", headers: headers
    get "/forum", headers: headers.merge("Referer" => "https://www.example.com/")
    run_beacon(headers)
    assert_equal 1, count("page", "/forum", Date.current)

    reset!
    get "/forum", headers: headers.merge("Referer" => "https://www.example.com/")
    assert_equal 1, count("agent", "Hidden bot (fake link from our site)", Date.current)
  ensure
    ActionController::Base.allow_forgery_protection = false
  end

  test "counts a person arriving from search and a crawler" do
    get "/", headers: { "User-Agent" => BROWSER, "Accept-Language" => "en-US", "Referer" => "https://www.google.com/", "CF-IPCountry" => "DE" }
    run_beacon("User-Agent" => BROWSER)
    get "/", headers: { "User-Agent" => "Mozilla/5.0 (compatible; GPTBot/1.2; +https://openai.com/gptbot)" }

    today = Date.current
    assert_equal 1, count("agent", "Person", today)
    assert_equal 1, count("agent", "GPTBot (OpenAI)", today)
    assert_equal 1, count("source", "Search", today)
    assert_equal 1, count("referrer", "Google", today)
    assert_equal 1, count("country", "DE", today)
    assert_equal 1, count("landing", "/", today)
  end

  test "shows referring links and search terms on the dashboard" do
    headers = { "User-Agent" => BROWSER, "Accept-Language" => "en-US" }
    get "/", headers: headers.merge("Referer" => "https://pitchfork.com/reviews/albums/furr/?utm_source=x")
    run_beacon(headers)
    get "/", headers: headers.merge("Referer" => "https://www.bing.com/search?q=blitzen+trapper")
    run_beacon(headers)

    log_in_as("Matt")
    get "/admin/traffic"

    assert_response :success
    assert_select "a[href='https://pitchfork.com/reviews/albums/furr']", "pitchfork.com/reviews/albums/furr"
    assert_select ".traffic-table__label", /blitzen trapper/
    assert_select "a[href='#{TrafficController::SEARCH_CONSOLE_URL}']"
  end

  test "adds to existing counters" do
    2.times do
      get "/", headers: { "User-Agent" => BROWSER, "Accept-Language" => "en-US" }
      run_beacon("User-Agent" => BROWSER)
    end

    assert_equal 2, count("source", "Direct", Date.current)
    assert_equal 2, count("page", "/", Date.current)
  end

  test "doesn't count redirects" do
    get "/home", headers: { "User-Agent" => BROWSER, "Accept-Language" => "en-US" }
    get "/account", headers: { "User-Agent" => BROWSER, "Accept-Language" => "en-US" }

    assert_equal 0, TrafficCount.count
  end

  test "counts a person's view only once their browser runs the page's script" do
    get "/forum", headers: { "User-Agent" => BROWSER, "Accept-Language" => "en-US" }
    assert_equal 0, TrafficCount.count

    run_beacon("User-Agent" => BROWSER)
    assert_equal 1, count("agent", "Person", Date.current)
    assert_equal 1, count("landing", "/forum", Date.current)
  end

  test "ignores page-view posts with a forged token or from a crawler" do
    post "/page_views", params: { token: "forged" }, headers: { "User-Agent" => BROWSER }
    assert_response :no_content

    get "/", headers: { "User-Agent" => BROWSER, "Accept-Language" => "en-US" }
    run_beacon("User-Agent" => "Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)")

    assert_equal 0, TrafficCount.count
  end

  test "crawler pages get no page-view script" do
    get "/", headers: { "User-Agent" => "Mozilla/5.0 (compatible; GPTBot/1.2; +https://openai.com/gptbot)" }

    assert_no_match "/page_views", response.body
    assert_equal 1, count("agent", "GPTBot (OpenAI)", Date.current)
  end

  test "a counting failure doesn't break the page" do
    get "/", headers: { "User-Agent" => BROWSER, "Accept-Language" => "en-US" }
    TrafficCount.stub(:increment, ->(*) { raise ActiveRecord::StatementInvalid, "boom" }) do
      run_beacon("User-Agent" => BROWSER)
      get "/", headers: { "User-Agent" => "Zapier" }
    end

    assert_response :success
  end

  test "doesn't count admins, even after they sign out" do
    log_in_as("Matt")
    get "/", headers: { "User-Agent" => BROWSER, "Accept-Language" => "en-US" }
    assert_no_match "/page_views", response.body
    assert_equal 0, TrafficCount.count

    get "/logout"
    get "/", headers: { "User-Agent" => BROWSER, "Accept-Language" => "en-US" }
    assert_no_match "/page_views", response.body
    assert_equal 0, TrafficCount.count
  end

  test "still counts signed-in fans" do
    log_in_as("fan")
    get "/", headers: { "User-Agent" => BROWSER, "Accept-Language" => "en-US" }
    run_beacon("User-Agent" => BROWSER)

    assert_equal 1, count("agent", "Person", Date.current)
  end

  test "the dashboard is for admins only" do
    log_in_as("fan")
    get traffic_path

    assert_redirected_to root_path
  end

  test "the dashboard shows sources, sites, countries and crawlers" do
    TrafficCount.increment({ "agent" => "Person", "page" => "/shows", "source" => "Social",
                             "referrer" => "Reddit", "landing" => "/shows", "country" => "FR" }, day: Date.current - 1)
    TrafficCount.increment({ "agent" => "Turnitin" })
    log_in_as("Matt")

    get traffic_path(days: 30)

    assert_response :success
    assert_select "h1", "Where traffic comes from"
    assert_match "Reddit", response.body
    assert_match "Social", response.body
    assert_select "[data-region=FR]"
    assert_match "Turnitin", response.body
  end

  private

  # Runs the page's page-view script the way a browser would.
  def run_beacon(headers = {})
    token = response.body[/data\.append\("token", "([^"]+)"\)/, 1]
    assert token, "page has no page-view script"
    post "/page_views", params: { token: token }, headers: headers
    assert_response :no_content
  end

  def count(dimension, value, day)
    TrafficCount.find_by(dimension: dimension, value: value, day: day)&.count.to_i
  end

  def log_in_as(login)
    user = User.new(login: login, password: "secret123")
    user.reset_persistence_token
    user.save!(validate: false)
    post "/user_session", params: { user_session: { login: login, password: "secret123" } }
  end
end
