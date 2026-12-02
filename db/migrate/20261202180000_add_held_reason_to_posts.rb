# A post held for the moderation queue is saved with visible: false and the
# reasons it looked spammy here. Approving clears it; rejecting deletes the post.
class AddHeldReasonToPosts < ActiveRecord::Migration[8.1]
  def change
    add_column :posts, :held_reason, :string
  end
end
