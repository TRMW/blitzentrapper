namespace :facebook_avatars do
  # Imports former Facebook login users' profile pictures as their avatars
  # (see FacebookAvatarImporter). Needs FACEBOOK_APP_ID and
  # FACEBOOK_CLIENT_TOKEN from the original Meta app. Reports what it would
  # do unless WRITE=1.
  desc "Copy Facebook profile pictures into former Facebook users' avatars"
  task import: :environment do
    app_id = ENV.fetch("FACEBOOK_APP_ID")
    client_token = ENV.fetch("FACEBOOK_CLIENT_TOKEN")
    dry_run = ENV["WRITE"] != "1"

    puts "#{FacebookAvatarImporter.candidates.count} Facebook users without an avatar"
    puts "Dry run: nothing is saved. Set WRITE=1 to import." if dry_run

    result = FacebookAvatarImporter.new(access_token: "#{app_id}|#{client_token}",
                                        dry_run: dry_run, logger: Logger.new($stdout)).run
    verb = dry_run ? "would import" : "imported"
    puts "#{verb} #{result.imported.size}, silhouette #{result.silhouette.size}, failed #{result.failed.size}"
  end
end
