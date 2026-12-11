# Copies former Facebook login users' profile pictures into their avatars.
#
# The forum used to hotlink graph.facebook.com/<fbid>/picture, but Facebook
# now answers that without an access token with a grey silhouette. With a
# token from the Meta app that issued the (app-scoped) ids, the Graph API
# still gives the real picture, so this fetches each one once and stores it
# like an uploaded avatar. The token is the app id and the app's client
# token (Meta app > Settings > Advanced > Client token), joined by "|".
#
# Users who already have an avatar, and pictures Facebook reports as a
# silhouette (the person removed theirs, or the id is gone), are skipped.
class FacebookAvatarImporter
  GRAPH_URL = "https://graph.facebook.com/v21.0".freeze
  PICTURE_SIZE = 400
  MAX_BYTES = 5.megabytes

  Result = Struct.new(:imported, :silhouette, :failed, keyword_init: true)

  def initialize(access_token:, dry_run: true, logger: Rails.logger)
    @access_token = access_token
    @dry_run = dry_run
    @logger = logger
  end

  def self.candidates
    User.where.not(fbid: [ nil, "" ]).where.missing(:avatar_attachment).order(:id)
  end

  def run(users = self.class.candidates)
    result = Result.new(imported: [], silhouette: [], failed: [])
    users.find_each do |user|
      outcome = import(user)
      result[outcome] << user
      @logger.info("facebook avatar #{outcome}: user #{user.id} (#{user.login})")
    end
    result
  end

  # Returns :imported, :silhouette or :failed.
  def import(user)
    picture = picture_info(user.fbid)
    return :failed if picture.nil?
    return :silhouette if picture["is_silhouette"]
    return :imported if @dry_run

    image = download(picture["url"])
    return :failed if image.nil?

    user.avatar.attach(io: StringIO.new(image), filename: "facebook-#{user.fbid}.jpg",
                       content_type: "image/jpeg")
    :imported
  rescue StandardError => e
    @logger.warn("facebook avatar failed for user #{user.id}: #{e.class}: #{e.message}")
    :failed
  end

  private
    def picture_info(fbid)
      uri = URI("#{GRAPH_URL}/#{ERB::Util.url_encode(fbid)}/picture")
      uri.query = { redirect: 0, width: PICTURE_SIZE, height: PICTURE_SIZE,
                    access_token: @access_token }.to_query
      response = get(uri)
      return unless response.is_a?(Net::HTTPSuccess)

      JSON.parse(response.body)["data"]
    end

    def download(url)
      uri = URI(url)
      return unless uri.is_a?(URI::HTTPS) && uri.host.end_with?(".fbcdn.net")

      response = get(uri)
      return unless response.is_a?(Net::HTTPSuccess)
      return unless response["content-type"].to_s.start_with?("image/")
      return if response.body.bytesize > MAX_BYTES

      response.body
    end

    def get(uri)
      Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 5, read_timeout: 15) do |http|
        http.get(uri.request_uri)
      end
    end
end
