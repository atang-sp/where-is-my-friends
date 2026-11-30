# frozen_string_literal: true

class WhereIsMyFriendsPracticeCompletion < ActiveRecord::Base
  belongs_to :practice_invitation, class_name: "WhereIsMyFriendsPracticeInvitation"
  belongs_to :user

  validates :completed_at, presence: true
  validates :user_id, uniqueness: { scope: :practice_invitation_id }
  validate :invitation_must_be_accepted
  validate :user_must_be_participant

  def self.record!(invitation:, user:, at: Time.current)
    existing = find_by(practice_invitation: invitation, user: user)
    return existing if existing

    create!(practice_invitation: invitation, user: user, completed_at: at)
  end

  private

  def invitation_must_be_accepted
    return if practice_invitation&.accepted?

    errors.add(:practice_invitation_id, :invalid)
  end

  def user_must_be_participant
    return if practice_invitation&.participant?(user)

    errors.add(:user_id, :invalid)
  end
end

# == Schema Information
#
# Table name: where_is_my_friends_practice_completions
#
#  id                     :bigint           not null, primary key
#  completed_at           :datetime         not null
#  created_at             :datetime         not null
#  updated_at             :datetime         not null
#  practice_invitation_id :bigint           not null
#  user_id                :integer          not null
#
# Indexes
#
#  idx_wimf_practice_completions_completed_at  (completed_at)
#  idx_wimf_practice_completions_invite_user   (practice_invitation_id,user_id) UNIQUE
#  idx_wimf_practice_completions_user          (user_id)
#
# Foreign Keys
#
#  fk_rails_...  (practice_invitation_id => where_is_my_friends_practice_invitations.id) ON DELETE => cascade
#  fk_rails_...  (user_id => users.id) ON DELETE => cascade
#
