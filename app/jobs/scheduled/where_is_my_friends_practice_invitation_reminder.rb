# frozen_string_literal: true

module Jobs
  class WhereIsMyFriendsPracticeInvitationReminder < ::Jobs::Scheduled
    every 1.hour

    MESSAGE_KEY =
      "where_is_my_friends.practice_invitations.reminder_notification_message"
    TITLE_KEY =
      "where_is_my_friends.practice_invitations.reminder_notification_title"
    TOPIC_TITLE_KEY =
      "where_is_my_friends.practice_invitations.reminder_notification_topic_title"

    def execute(_args)
      return unless SiteSetting.where_is_my_friends_enabled
      return unless SiteSetting.where_is_my_friends_practice_invitations_enabled

      hours =
        SiteSetting.where_is_my_friends_practice_invitation_reminder_hours.to_i
      return if hours <= 0

      candidates =
        WhereIsMyFriendsPracticeInvitation
          .reminder_candidates(
            before: hours.hours.ago,
            after: WhereIsMyFriendsPracticeInvitation::REMINDER_MAX_AGE.ago
          )
          .order(:created_at, :id)
          .includes(:sender, recipient: :user_option)

      candidates
        .group_by(&:recipient_id)
        .each do |recipient_id, invitations|
          remindable =
            invitations.select { |invitation| remindable?(invitation) }
          next if remindable.empty?

          remind(recipient_id, remindable)
        end
    end

    private

    def remind(recipient_id, invitations)
      recipient = invitations.first.recipient
      return if recipient.blank?

      ids = invitations.map(&:id)
      sent = false

      WhereIsMyFriendsPracticeInvitation.transaction do
        claimed_ids =
          WhereIsMyFriendsPracticeInvitation
            .where(id: ids, reminder_sent_at: nil)
            .lock
            .pluck(:id)
        raise ActiveRecord::Rollback if claimed_ids.empty?

        WhereIsMyFriendsPracticeInvitation.where(id: claimed_ids).update_all(
          reminder_sent_at: Time.current,
          updated_at: Time.current
        )

        notification =
          Notification.new(
            user: recipient,
            notification_type: Notification.types[:custom],
            data: {
              title: TITLE_KEY,
              message: MESSAGE_KEY,
              topic_title:
                I18n.t(
                  TOPIC_TITLE_KEY,
                  count: claimed_ids.size,
                  locale: recipient.effective_locale
                ),
              action_url: "/where-is-my-friends/interests",
              where_is_my_friends: true,
              notification_source:
                WhereIsMyFriendsPracticeInvitation::REMINDER_SOURCE,
              practice_invitation_ids: claimed_ids
            }.to_json
          )
        notification.skip_send_email = true
        notification.save!
        sent = true
      end

      return unless sent

      WhereIsMyFriendsEvent.create!(
        user_id: recipient_id,
        event_name: "practice_invitation_reminder_sent"
      )
    rescue StandardError
      # Individual failures must not abort the batch.
    end

    def remindable?(invitation)
      recipient = invitation.recipient
      sender = invitation.sender
      return false if recipient.blank? || sender.blank?
      return false unless eligible_user?(recipient) && eligible_user?(sender)
      unless recipient.user_option&.where_is_my_friends_accept_practice_invitations?
        return false
      end

      !blocked_relationship?(sender.id, recipient.id)
    end

    def eligible_user?(user)
      user.active? && !user.staged? && !user.suspended? && !user.silenced?
    end

    def blocked_relationship?(sender_id, recipient_id)
      muted =
        MutedUser.where(
          "(user_id = :sender AND muted_user_id = :recipient) OR " \
            "(user_id = :recipient AND muted_user_id = :sender)",
          sender: sender_id,
          recipient: recipient_id
        ).exists?
      return true if muted

      IgnoredUser
        .where(
          "(user_id = :sender AND ignored_user_id = :recipient) OR " \
            "(user_id = :recipient AND ignored_user_id = :sender)",
          sender: sender_id,
          recipient: recipient_id
        )
        .where("expiring_at > ?", Time.current)
        .exists?
    end
  end
end
