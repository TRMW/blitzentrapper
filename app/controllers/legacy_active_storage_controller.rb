# Redirects Active Storage URLs from the Rails 6 era to their current URLs.
#
# Crawlers and old pages still request avatar and record cover images by URLs
# that were signed with secret keys the app no longer has (the Heroku era),
# so Active Storage can't verify them and answers 404. The ids inside those
# URLs are readable, so this reads them without checking the old signature.
#
# That is safe because it only ever redirects to images the site already shows
# publicly: blobs attached as a user's avatar or a record's cover, at the sizes
# the site used. It never deserializes the payload (no Marshal.load); it only
# matches the two shapes Rails 6 wrote.
class LegacyActiveStorageController < ActionController::Base
  # The legacy metadata envelope, Base64 of '{"_rails":{"message":'.
  LEGACY_PREFIX = "eyJfcmFpbHMiOnsibWVzc2FnZSI6".freeze

  PUBLIC_ATTACHMENTS = { "User" => "avatar", "Record" => "cover" }.freeze
  SIZES = %w[30x30 115x115 240x240 400x400].freeze

  def representation
    blob = public_blob or return head(:not_found)
    size = legacy_size(params[:variation_key]) or return head(:not_found)

    if blob.variable?
      redirect_to rails_representation_path(blob.variant(resize: size), only_path: true), status: :moved_permanently
    else
      redirect_to rails_blob_path(blob, only_path: true), status: :moved_permanently
    end
  end

  def blob
    blob = public_blob or return head(:not_found)
    redirect_to rails_blob_path(blob, only_path: true), status: :moved_permanently
  end

  private
    def public_blob
      id = legacy_blob_id(params[:signed_blob_id])
      return unless id

      attached = ActiveStorage::Attachment.where(blob_id: id).any? do |attachment|
        PUBLIC_ATTACHMENTS[attachment.record_type] == attachment.name
      end
      ActiveStorage::Blob.find_by(id: id) if attached
    end

    # Marshal.dump(integer), e.g. "\x04\bi\x02\x1E\x01" for 286.
    def legacy_blob_id(signed_id)
      bytes = legacy_message(signed_id, "blob_id")
      return unless bytes&.start_with?("\x04\bi".b)

      marshal_integer(bytes.byteslice(3..))
    end

    # Marshal.dump({ resize: "115x115" }).
    def legacy_size(variation_key)
      bytes = legacy_message(variation_key, "variation")
      match = bytes&.match(/\A\x04\x08\{\x06:\x0BresizeI".(\d+x\d+)\x06:\x06E[TF]\z/mn)
      match[1] if match && SIZES.include?(match[1])
    end

    # The payload of '{"_rails":{"message":"<Base64>","exp":null,"pur":"<purpose>"}}--<digest>'.
    def legacy_message(signed, purpose)
      return unless signed.is_a?(String) && signed.start_with?(LEGACY_PREFIX)

      envelope = JSON.parse(Base64.strict_decode64(signed.split("--").first))["_rails"]
      return unless envelope.is_a?(Hash) && envelope["pur"] == purpose && envelope["exp"].nil?

      Base64.strict_decode64(envelope["message"].to_s).b
    rescue ArgumentError, JSON::ParserError
      nil
    end

    # Positive integers only: one byte n + 5 for 1..122, or a byte count 1..4
    # followed by that many little-endian bytes.
    def marshal_integer(bytes)
      first = bytes.getbyte(0)
      return unless first

      if first.between?(6, 127) && bytes.bytesize == 1
        first - 5
      elsif first.between?(1, 4) && bytes.bytesize == first + 1
        bytes.byteslice(1, first).bytes.each_with_index.sum { |byte, i| byte << (8 * i) }
      end
    end
end
