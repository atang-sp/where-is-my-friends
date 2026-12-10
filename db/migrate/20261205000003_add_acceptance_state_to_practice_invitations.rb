# frozen_string_literal: true

class AddAcceptanceStateToPracticeInvitations < ActiveRecord::Migration[7.0]
  def change
    add_column :where_is_my_friends_practice_invitations,
               :accepting_at,
               :datetime
    add_column :where_is_my_friends_practice_invitations,
               :chat_message_id,
               :bigint
  end
end
