# frozen_string_literal: true

class HardenUserTagPendingUniqueness < ActiveRecord::Migration[7.0]
  disable_ddl_transaction!

  def up
    remove_index :where_is_my_friends_user_tags,
                 name: "idx_wimf_user_tags_pending_target_label",
                 algorithm: :concurrently,
                 if_exists: true

    remove_index :where_is_my_friends_user_tags,
                 name: "idx_wimf_user_tags_proposer_target_label",
                 algorithm: :concurrently,
                 if_exists: true

    add_index :where_is_my_friends_user_tags,
              "proposer_id, target_user_id, LOWER(label)",
              unique: true,
              where: "status = 'pending'",
              name: "idx_wimf_user_tags_pending_target_label",
              algorithm: :concurrently
  end

  def down
    remove_index :where_is_my_friends_user_tags,
                 name: "idx_wimf_user_tags_pending_target_label",
                 algorithm: :concurrently,
                 if_exists: true

    add_index :where_is_my_friends_user_tags,
              %i[proposer_id target_user_id label],
              unique: true,
              name: "idx_wimf_user_tags_proposer_target_label",
              algorithm: :concurrently
  end
end
