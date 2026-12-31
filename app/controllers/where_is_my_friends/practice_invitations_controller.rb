# frozen_string_literal: true

module WhereIsMyFriends
  class PracticeInvitationsController < ::ApplicationController
    requires_plugin "where-is-my-friends"

    before_action :ensure_logged_in
    before_action :ensure_feature_enabled

    def index
      mark_reminder_notifications_read

      render json: {
               incoming:
                 serialize_many(
                   WhereIsMyFriendsPracticeInvitation
                     .where(recipient_id: current_user.id)
                     .includes(:sender, :recipient, :practice_completions)
                     .recent_first
                     .limit(50),
                 ),
               outgoing:
                 serialize_many(
                   WhereIsMyFriendsPracticeInvitation
                     .where(sender_id: current_user.id)
                     .includes(:sender, :recipient, :practice_completions)
                     .recent_first
                     .limit(50),
                 ),
               accepting_invitations:
                 current_user.user_option.where_is_my_friends_accept_practice_invitations?,
             }
    end

    def by_channel
      channel_id = params[:chat_channel_id].to_i
      topic_id = params[:pm_topic_id].to_i
      return render json: { invitation: nil } if channel_id <= 0 && topic_id <= 0

      scope =
        WhereIsMyFriendsPracticeInvitation.where(status: "accepted").where(
          "sender_id = :uid OR recipient_id = :uid",
          uid: current_user.id,
        )
      scope =
        if channel_id > 0
          scope.where(chat_channel_id: channel_id)
        else
          scope.where(pm_topic_id: topic_id)
        end

      invitation =
        scope
          .includes(:sender, :recipient, :practice_completions)
          .order(responded_at: :desc, id: :desc)
          .first

      render json: { invitation: invitation ? serialize(invitation) : nil }
    end

    def availability
      recipient = User.find_by_username(params[:username].to_s)
      raise Discourse::NotFound unless recipient

      eligibility = PracticeInvitationEligibility.new(sender: current_user, recipient: recipient)
      onboarding_incomplete = sender_onboarding_incomplete?
      unless eligibility.can_invite?
        return(
          render json: {
                   available: false,
                   sender_onboarding_incomplete: onboarding_incomplete,
                   interests: [],
                   starter_topics: [],
                   channel_mode: nil,
                 }
        )
      end

      interests = eligibility.common_interests
      render json: {
               recipient_id: recipient.id,
               username: recipient.username,
               name: recipient.name,
               available: true,
               sender_onboarding_incomplete: onboarding_incomplete,
               channel_mode: eligibility.preferred_channel_mode,
               recipient_low_activity: recipient_low_activity?(recipient),
               interests: interests.map { |tag| serialize_tag(tag) },
               starter_topics: starter_topics_payload,
             }
    end

    def create
      recipient = User.find_by(id: params[:recipient_id].to_i)
      raise Discourse::NotFound unless recipient

      eligibility = PracticeInvitationEligibility.new(sender: current_user, recipient: recipient)
      reason = eligibility.unavailable_reason(require_profile: false)
      return render_invitation_error(:trust_level, status: 403) if reason == :trust_level
      return render_invitation_error(:unavailable) if reason.present?

      tag, interest_name = resolve_invitation_topic(eligibility, recipient)
      return render_invitation_error(:unavailable) if interest_name.blank?

      return render_invitation_error(:daily_limit, status: 429) if daily_limit_reached?
      return render_invitation_error(:duplicate) if pending_pair?(recipient)

      RateLimiter.new(
        current_user,
        "where-is-my-friends-practice-invitation",
        daily_limit,
        1.day,
      ).performed!

      filtered_safety_items =
        Array(params[:safety_items])
          .map(&:to_s)
          .select { |item| WhereIsMyFriendsPracticeInvitation::VALID_SAFETY_ITEMS.include?(item) }

      invitation = nil
      WhereIsMyFriendsPracticeInvitation.transaction do
        invitation =
          WhereIsMyFriendsPracticeInvitation.create!(
            sender: current_user,
            recipient: recipient,
            tag: tag,
            interest_name: interest_name,
            proposed_at: proposed_at,
            note: params[:note].to_s.strip.presence,
            safety_items: filtered_safety_items,
          )
        create_notification(invitation)
      end
      render json: { invitation: serialize(invitation) }
    rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique
      render_invitation_error(:invalid)
    rescue ArgumentError
      render_invitation_error(:invalid)
    end

    def accept
      invitation = incoming_invitation
      if invitation.accepted? && invitation.conversation_ready?
        return render json: { invitation: serialize(invitation) }
      end

      invitation.with_lock do
        if invitation.accepted? && invitation.conversation_ready?
          return render json: { invitation: serialize(invitation) }
        end
        return render_invitation_error(:invalid_state) unless invitation.pending?
        return render_invitation_error(:invalid_state) if invitation.accept_claim_active?

        invitation.update!(accepting_at: Time.current)
      end

      begin
        eligibility =
          PracticeInvitationEligibility.new(
            sender: invitation.sender,
            recipient: invitation.recipient,
          )
        unless eligibility.communication_available?
          release_accept_claim(invitation)
          return render_invitation_error(:private_messages_unavailable)
        end

        channel_id, pm_topic_id =
          create_accepted_conversation!(invitation, eligibility)
        if channel_id.nil? && pm_topic_id.nil?
          release_accept_claim(invitation)
          return render_invitation_error(:private_messages_unavailable)
        end

        invitation.with_lock do
          unless invitation.pending? || invitation.accepting?
            return render_invitation_error(:invalid_state)
          end

          invitation.update!(
            status: "accepted",
            responded_at: Time.current,
            chat_channel_id: channel_id || invitation.chat_channel_id,
            pm_topic_id: pm_topic_id || invitation.pm_topic_id,
            accepting_at: nil,
          )
        end
      rescue StandardError
        release_accept_claim(invitation)
        raise
      end

      if invitation.pm_topic_id.present?
        record_observability_event("practice_invitation_pm_fallback")
      end
      mark_notification_read(invitation)
      create_accepted_notification(invitation)

      render json: { invitation: serialize(invitation.reload) }
    end

    def decline
      respond_with("declined")
    end

    def ignore
      respond_with("ignored")
    end

    def cancel
      invitation =
        WhereIsMyFriendsPracticeInvitation.find_by!(id: params[:id], sender_id: current_user.id)
      updated = false
      invitation.with_lock do
        if invitation.pending?
          invitation.cancel!
          updated = true
        end
      end
      return render_invitation_error(:invalid_state) unless updated

      mark_notification_read_for_user(invitation, user_id: invitation.recipient_id)
      render json: { invitation: serialize(invitation) }
    end

    def complete
      invitation = participant_invitation
      return render_invitation_error(:invalid_state) unless invitation.accepted?

      created_completion = false
      invitation.with_lock do
        return render_invitation_error(:invalid_state) unless invitation.accepted?

        already_completed = invitation.practice_completions.exists?(user_id: current_user.id)
        WhereIsMyFriendsPracticeCompletion.record!(invitation: invitation, user: current_user)
        created_completion = !already_completed
      end
      if created_completion
        record_observability_event("practice_invitation_completed")
        mark_notification_read(invitation)
        unless invitation.practice_completions.where.not(user_id: current_user.id).exists?
          create_completed_notification(invitation)
        end
      end

      render json: { invitation: serialize(invitation.reload) }
    end

    private

    def ensure_feature_enabled
      unless SiteSetting.where_is_my_friends_enabled &&
               SiteSetting.where_is_my_friends_practice_invitations_enabled
        raise Discourse::NotFound
      end
    end

    def resolve_invitation_topic(eligibility, recipient)
      if params[:tag_id].present?
        tag = eligibility.common_interests.find { |interest| interest.id == params[:tag_id].to_i }
        return nil, nil unless tag

        [tag, tag.name]
      elsif params[:starter_key].present?
        starter_key = params[:starter_key].to_s
        return nil, nil if WhereIsMyFriendsPracticeInvitation::STARTER_TOPICS.exclude?(starter_key)

        label =
          I18n.t(
            "where_is_my_friends.practice_invitations.starters.#{starter_key}",
            locale: recipient.effective_locale,
          )
        [nil, label]
      else
        [nil, nil]
      end
    end

    def create_accepted_conversation!(invitation, eligibility)
      if invitation.chat_channel_id.present?
        return [invitation.chat_channel_id, nil] if ensure_chat_message!(invitation)

        return [nil, nil]
      end

      if eligibility.chat_dm_available?
        channel = create_chat_channel!(invitation)
        if channel
          invitation.update_columns(chat_channel_id: channel.id)
          return [channel.id, nil] if ensure_chat_message!(invitation)

          return [nil, nil]
        end
      end

      return [nil, invitation.pm_topic_id] if invitation.pm_topic_id.present?

      if eligibility.pm_available?
        post = create_pm!(invitation)
        return [nil, post.topic_id] if post&.topic_id.present?
      end

      [nil, nil]
    end

    def ensure_chat_message!(invitation)
      return true if invitation.chat_message_id.present?

      message_result =
        ::Chat::CreateMessage.call(
          guardian: Guardian.new(current_user),
          params: {
            chat_channel_id: invitation.chat_channel_id,
            message: invitation.response_message(locale: current_user.effective_locale),
          },
        )
      return false unless message_result&.success?

      message_id = message_result.message_instance&.id
      invitation.update_columns(chat_message_id: message_id) if message_id
      true
    rescue StandardError => e
      Rails.logger.warn(
        "WhereIsMyFriends Chat DM fallback for invitation #{invitation.id}: #{e.class}",
      )
      false
    end

    def create_chat_channel!(invitation)
      channel_result =
        ::Chat::CreateDirectMessageChannel.call(
          guardian: Guardian.new(current_user),
          params: {
            target_usernames: [invitation.sender.username],
            upsert: true,
          },
        )
      channel = channel_result&.channel
      return unless channel_result&.success? && channel

      channel
    rescue StandardError => e
      Rails.logger.warn(
        "WhereIsMyFriends Chat DM channel for invitation #{invitation.id}: #{e.class}",
      )
      nil
    end

    def create_pm!(invitation)
      post =
        PostCreator.create!(
          current_user,
          archetype: Archetype.private_message,
          target_usernames: invitation.sender.username,
          title:
            I18n.t(
              "where_is_my_friends.practice_invitations.pm_title",
              interest: invitation.interest_name,
              locale: current_user.effective_locale,
            ),
          raw: invitation.response_message(locale: current_user.effective_locale),
        )
      invitation.update_columns(pm_topic_id: post.topic_id) if post&.topic_id.present?
      post
    rescue StandardError => e
      Rails.logger.warn(
        "WhereIsMyFriends PM fallback for invitation #{invitation.id}: #{e.class}",
      )
      nil
    end

    def release_accept_claim(invitation)
      return if invitation.blank?

      invitation.with_lock do
        invitation.update_columns(accepting_at: nil) if invitation.pending?
      end
    rescue StandardError
      nil
    end

    def starter_topics_payload
      WhereIsMyFriendsPracticeInvitation::STARTER_TOPICS.map do |key|
        {
          key: key,
          name:
            I18n.t(
              "where_is_my_friends.practice_invitations.starters.#{key}",
              locale: current_user.effective_locale,
            ),
        }
      end
    end

    def incoming_invitation
      WhereIsMyFriendsPracticeInvitation.find_by!(id: params[:id], recipient_id: current_user.id)
    end

    def participant_invitation
      WhereIsMyFriendsPracticeInvitation
        .where(id: params[:id])
        .where("sender_id = :uid OR recipient_id = :uid", uid: current_user.id)
        .first!
    end

    def record_observability_event(event_name)
      WhereIsMyFriendsEvent.create!(user_id: current_user.id, event_name: event_name)
    rescue ActiveRecord::RecordInvalid, StandardError
      # Observability must not block invitation flows.
    end

    def respond_with(status)
      invitation = incoming_invitation
      updated = false
      invitation.with_lock do
        if invitation.pending?
          invitation.update!(status: status, responded_at: Time.current)
          updated = true
        end
      end
      return render_invitation_error(:invalid_state) unless updated

      mark_notification_read(invitation)
      render json: { invitation: serialize(invitation) }
    end

    def daily_limit
      SiteSetting.where_is_my_friends_practice_invitation_daily_limit
    end

    def recipient_low_activity?(recipient)
      return false if recipient.user_option&.hide_presence

      recipient.last_seen_at.blank? || recipient.last_seen_at < 30.days.ago
    end

    def daily_limit_reached?
      WhereIsMyFriendsPracticeInvitation.where(
        sender_id: current_user.id,
        created_at: 1.day.ago..,
      ).count >= daily_limit
    end

    def pending_pair?(recipient)
      WhereIsMyFriendsPracticeInvitation
        .where(status: "pending")
        .where(
          "(sender_id = :sender AND recipient_id = :recipient) OR " \
            "(sender_id = :recipient AND recipient_id = :sender)",
          sender: current_user.id,
          recipient: recipient.id,
        )
        .exists?
    end

    def proposed_at
      return if params[:proposed_at].blank?

      value = Time.zone.parse(params[:proposed_at].to_s)
      raise ArgumentError if value.blank? || value < 5.minutes.ago || value > 1.year.from_now

      value
    end

    def create_notification(invitation)
      Notification.create!(
        user: invitation.recipient,
        notification_type: Notification.types[:custom],
        data: {
          title: "where_is_my_friends.practice_invitations.notification_title",
          message: "where_is_my_friends.practice_invitations.notification_message",
          display_username: invitation.sender.username,
          username: invitation.sender.username,
          user_id: invitation.sender.id,
          user_avatar_template: invitation.sender.avatar_template,
          topic_title: invitation.preset_message(locale: invitation.recipient.effective_locale),
          action_url: "/where-is-my-friends/interests",
          practice_invitation_id: invitation.id,
        }.to_json,
      )
    end

    def create_accepted_notification(invitation)
      Notification.create!(
        user: invitation.sender,
        notification_type: Notification.types[:custom],
        data: {
          title: "where_is_my_friends.practice_invitations.accepted_notification_title",
          message: "where_is_my_friends.practice_invitations.accepted_notification_message",
          display_username: invitation.recipient.username,
          username: invitation.recipient.username,
          user_id: invitation.recipient.id,
          user_avatar_template: invitation.recipient.avatar_template,
          topic_title: invitation.interest_name,
          action_url: invitation.conversation_url || "/where-is-my-friends/interests",
          practice_invitation_id: invitation.id,
        }.to_json,
      )
    rescue StandardError
      # Notification must not block acceptance.
    end

    def create_completed_notification(invitation)
      partner = invitation.sender_id == current_user.id ? invitation.recipient : invitation.sender
      Notification.create!(
        user: partner,
        notification_type: Notification.types[:custom],
        data: {
          title: "where_is_my_friends.practice_invitations.completed_notification_title",
          message: "where_is_my_friends.practice_invitations.completed_notification_message",
          display_username: current_user.username,
          username: current_user.username,
          user_id: current_user.id,
          user_avatar_template: current_user.avatar_template,
          topic_title: invitation.interest_name,
          action_url: invitation.conversation_url || "/where-is-my-friends/interests",
          practice_invitation_id: invitation.id,
        }.to_json,
      )
    rescue StandardError
      # Notification must not block completion.
    end

    def mark_notification_read(invitation)
      mark_notification_read_for_user(invitation, user_id: current_user.id)
    end

    def mark_notification_read_for_user(invitation, user_id:)
      Notification
        .where(user_id: user_id, notification_type: Notification.types[:custom], read: false)
        .where(
          "data::jsonb ->> 'practice_invitation_id' = ? OR " \
            "data::jsonb ->> 'notification_source' = ?",
          invitation.id.to_s,
          WhereIsMyFriendsPracticeInvitation::REMINDER_SOURCE,
        )
        .update_all(read: true, updated_at: Time.current)
    end

    def mark_reminder_notifications_read
      Notification
        .where(user_id: current_user.id, notification_type: Notification.types[:custom], read: false)
        .where(
          "data::jsonb ->> 'notification_source' = ?",
          WhereIsMyFriendsPracticeInvitation::REMINDER_SOURCE,
        )
        .update_all(read: true, updated_at: Time.current)
    end

    def serialize_many(scope)
      scope.map { |invitation| serialize(invitation) }
    end

    def serialize(invitation)
      completions = invitation.practice_completions.to_a
      my_completion = completions.find { |c| c.user_id == current_user.id }
      partner_completion = completions.find { |c| c.user_id != current_user.id }

      {
        id: invitation.id,
        status: invitation.status,
        sender: serialize_user(invitation.sender),
        recipient: serialize_user(invitation.recipient),
        interest: {
          id: invitation.tag_id,
          name: invitation.interest_name,
        },
        proposed_at: invitation.proposed_at,
        note: invitation.note,
        safety_items: Array(invitation.safety_items),
        preset_message: invitation.preset_message(locale: current_user.effective_locale),
        responded_at: invitation.responded_at,
        pm_topic_id: invitation.pm_topic_id,
        chat_channel_id: invitation.chat_channel_id,
        pm_url: ("/t/#{invitation.pm_topic_id}" if invitation.pm_topic_id.present?),
        conversation_url: invitation.conversation_url,
        completed: completions.any?,
        mutually_completed: completions.size >= 2,
        completed_by_me: my_completion.present?,
        completed_by_partner: partner_completion.present?,
        my_completed_at: my_completion&.completed_at,
        partner_completed_at: partner_completion&.completed_at,
        created_at: invitation.created_at,
      }
    end

    def serialize_user(user)
      { id: user.id, username: user.username, name: user.name }
    end

    def serialize_tag(tag)
      { id: tag.id, name: tag.name }
    end

    def sender_onboarding_incomplete?
      SiteSetting.where_is_my_friends_interest_onboarding_enabled &&
        InterestVisibility.onboarding_state(current_user) != "complete"
    end

    def render_invitation_error(reason, status: 422)
      render_json_error(
        I18n.t("where_is_my_friends.practice_invitations.errors.#{reason}"),
        status: status,
      )
    end
  end
end
