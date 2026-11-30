# frozen_string_literal: true

class CreatePracticeCompletions < ActiveRecord::Migration[7.0]
  def change
    create_table :where_is_my_friends_practice_completions do |t|
      t.bigint :practice_invitation_id, null: false
      t.integer :user_id, null: false
      t.datetime :completed_at, null: false
      t.timestamps
    end

    add_index :where_is_my_friends_practice_completions,
              %i[practice_invitation_id user_id],
              unique: true,
              name: "idx_wimf_practice_completions_invite_user"
    add_index :where_is_my_friends_practice_completions,
              :user_id,
              name: "idx_wimf_practice_completions_user"
    add_index :where_is_my_friends_practice_completions,
              :completed_at,
              name: "idx_wimf_practice_completions_completed_at"

    add_foreign_key :where_is_my_friends_practice_completions,
                    :where_is_my_friends_practice_invitations,
                    column: :practice_invitation_id,
                    on_delete: :cascade
    add_foreign_key :where_is_my_friends_practice_completions,
                    :users,
                    column: :user_id,
                    on_delete: :cascade
  end
end
