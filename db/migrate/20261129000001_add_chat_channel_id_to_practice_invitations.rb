# frozen_string_literal: true

class AddChatChannelIdToPracticeInvitations < ActiveRecord::Migration[7.0]
  def change
    add_column :where_is_my_friends_practice_invitations,
               :chat_channel_id,
               :bigint
    add_index :where_is_my_friends_practice_invitations,
              :chat_channel_id,
              name: "idx_wimf_practice_invites_chat_channel"
  end
end
