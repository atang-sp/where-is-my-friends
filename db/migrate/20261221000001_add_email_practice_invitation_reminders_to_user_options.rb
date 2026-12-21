# frozen_string_literal: true

class AddEmailPracticeInvitationRemindersToUserOptions < ActiveRecord::Migration[7.0]
  def change
    add_column :user_options,
               :where_is_my_friends_email_practice_invitation_reminders,
               :boolean,
               default: true,
               null: false
  end
end
