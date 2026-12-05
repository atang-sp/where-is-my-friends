# frozen_string_literal: true

class AddCreatedAtIndexToWhereIsMyFriendsEvents < ActiveRecord::Migration[
  7.0
]
  disable_ddl_transaction!

  def change
    remove_index :where_is_my_friends_events,
                 name: "idx_wimf_events_created_at_event_name",
                 algorithm: :concurrently,
                 if_exists: true

    add_index :where_is_my_friends_events,
              %i[created_at event_name],
              name: "idx_wimf_events_created_at_event_name",
              algorithm: :concurrently
  end
end
