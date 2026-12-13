# frozen_string_literal: true

class AddReminderSentAtToPracticeInvitations < ActiveRecord::Migration[7.0]
  disable_ddl_transaction!

  def up
    add_column :where_is_my_friends_practice_invitations,
               :reminder_sent_at,
               :datetime,
               if_not_exists: true

    remove_index :where_is_my_friends_practice_invitations,
                 name: "idx_wimf_practice_invites_pending_reminder",
                 algorithm: :concurrently,
                 if_exists: true

    add_index :where_is_my_friends_practice_invitations,
              %i[status created_at],
              where: "reminder_sent_at IS NULL",
              name: "idx_wimf_practice_invites_pending_reminder",
              algorithm: :concurrently
  end

  def down
    remove_index :where_is_my_friends_practice_invitations,
                 name: "idx_wimf_practice_invites_pending_reminder",
                 algorithm: :concurrently,
                 if_exists: true

    remove_column :where_is_my_friends_practice_invitations,
                  :reminder_sent_at,
                  :datetime
  end
end
