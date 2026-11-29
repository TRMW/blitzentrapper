# frozen_string_literal: true

require "test_helper"

# Active Storage URLs written by Rails 6 (Marshal payloads in the old metadata
# envelope) must still resolve, because crawlers and old pages keep requesting
# them. Most were signed with secret keys the app no longer has, so
# LegacyActiveStorageController redirects them for public images. Ones signed
# with the current key also verify (config/initializers/message_verifier_rotator.rb).
class LegacyActiveStorageUrlTest < ActionDispatch::IntegrationTest
  LOST_KEY = "an old Heroku-era secret_key_base we no longer have"

  setup do
    @user = User.new(login: "longtime fan", password: "secret123")
    @user.reset_persistence_token
    @user.save!(validate: false)
    @user.avatar.attach(io: image, filename: "avatar.gif")
    @avatar = @user.avatar.blob
  end

  test "an avatar URL signed with a lost key redirects to the current image" do
    get legacy_representation_path(@avatar, "115x115")

    assert_response :moved_permanently
    assert_redirected_to rails_representation_path(@avatar.variant(resize: "115x115"), only_path: true)

    follow_redirect!
    assert_response :redirect
  end

  test "the tiny avatar size and record covers redirect too" do
    record = Record.new(title: "Furr", release_date: Date.new(2008, 9, 23))
    record.cover.attach(io: image, filename: "furr.gif")
    record.save!

    get legacy_representation_path(@avatar, "30x30")
    assert_redirected_to rails_representation_path(@avatar.variant(resize: "30x30"), only_path: true)

    get legacy_representation_path(record.cover.blob, "240x240")
    assert_redirected_to rails_representation_path(record.cover.blob.variant(resize: "240x240"), only_path: true)
  end

  test "an original avatar URL signed with a lost key redirects to the file" do
    get "/rails/active_storage/blobs/#{legacy_signed(@avatar.id, "blob_id")}/avatar.gif"

    assert_response :moved_permanently
    assert_redirected_to rails_blob_path(@avatar, only_path: true)
  end

  test "only public images at the old sizes are redirected" do
    other = ActiveStorage::Blob.create_and_upload!(io: image, filename: "private.gif")
    get legacy_representation_path(other, "115x115")
    assert_response :not_found

    get legacy_representation_path(@avatar, "2000x2000")
    assert_response :not_found

    get "/rails/active_storage/representations/#{legacy_signed(@avatar.id, "variation")}/" \
      "#{legacy_signed({ resize: "115x115" }, "variation")}/avatar.gif"
    assert_response :not_found

    get "/rails/active_storage/blobs/eyJfcmFpbHMiOnsibWVzc2FnZSI6garbage--0000/avatar.gif"
    assert_response :not_found
  end

  test "current URLs still work" do
    get rails_blob_path(@avatar, only_path: true)
    assert_response :redirect

    get rails_representation_path(@avatar.variant(resize: "115x115"), only_path: true)
    assert_response :redirect
  end

  test "Rails 6 signatures made with the current key still verify" do
    old_key = ActiveSupport::KeyGenerator.new(
      Rails.application.secret_key_base, iterations: 1000, hash_digest_class: OpenSSL::Digest::SHA1
    ).generate_key("ActiveStorage")

    assert_equal @avatar.id, ActiveStorage.verifier.verify(legacy_signed(@avatar.id, "blob_id", key: old_key), purpose: :blob_id)
    assert_nil ActiveStorage.verifier.verified(legacy_signed(@avatar.id, "blob_id"), purpose: :blob_id)
  end

  test "new URLs are signed with the current keys" do
    current = ActiveSupport::KeyGenerator.new(
      Rails.application.secret_key_base, iterations: 1000, hash_digest_class: OpenSSL::Digest::SHA256
    ).generate_key("ActiveStorage")
    verifier = ActiveSupport::MessageVerifier.new(current, digest: "SHA1", serializer: JSON)

    assert_equal @avatar.id, verifier.verify(@avatar.signed_id, purpose: :blob_id)
  end

  private

  def image
    File.open(Rails.root.join("app/assets/images/bg-button.gif"))
  end

  def legacy_representation_path(blob, size)
    "/rails/active_storage/representations/#{legacy_signed(blob.id, "blob_id")}/" \
      "#{legacy_signed({ resize: size }, "variation")}/#{blob.filename}"
  end

  # What Rails 6.0's ActiveStorage.verifier wrote, e.g.
  # eyJfcmFpbHMiOnsibWVzc2FnZSI6IkJBaHBBaDRCIiwiZXhwIjpudWxsLCJwdXIiOiJibG9iX2lkIn19--69cb4023...
  def legacy_signed(value, purpose, key: ActiveSupport::KeyGenerator.new(LOST_KEY, iterations: 1000).generate_key("ActiveStorage"))
    envelope = { "_rails" => { "message" => Base64.strict_encode64(Marshal.dump(value)), "exp" => nil, "pur" => purpose } }
    data = Base64.strict_encode64(envelope.to_json)
    "#{data}--#{OpenSSL::HMAC.hexdigest("SHA1", key, data)}"
  end
end
