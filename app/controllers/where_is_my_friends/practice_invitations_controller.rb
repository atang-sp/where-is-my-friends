# frozen_string_literal: true

module WhereIsMyFriends
  class PracticeInvitationsController < ::ApplicationController
    requires_plugin "where-is-my-friends"

    before_action :ensure_logged_in
    before_action :ensure_feature_enabled

    def index
      render json: {
               incoming:
                 serialize_many(
                   WhereIsMyFriendsPracticeInvitation
                     .where(recipient_id: current_user.id)
                     .recent_first
                     .limit(50)
                 ),
               outgoing:
                 serialize_many(
                   WhereIsMyFriendsPracticeInvitation
                     .where(sender_id: current_user.id)
                     .recent_first
                     .limit(50)
                 ),
               accepting_invitations:
                 current_user.user_option.where_is_my_friends_accept_practice_invitations?
             }
    end

    def availability
      recipient = User.find_by_username(params[:username].to_s)
      raise Discourse::NotFound unless recipient

      eligibility =
        PracticeInvitationEligibility.new(
          sender: current_user,
          recipient: recipient
        )
      unless eligibility.can_invite?
        return(
          render json: {
                   available: false,
                   interests: [],
                   starter_topics: [],
                   channel_mode: nil
                 }
        )
      end

      interests = eligibility.common_interests
      render json: {
               recipient_id: recipient.id,
               username: recipient.username,
               name: recipient.name,
               available: true,
               channel_mode: eligibility.preferred_channel_mode,
               interests: interests.map { |tag| serialize_tag(tag) },
               starter_topics: starter_topics_payload
             }
    end

    def create
      recipient = User.find_by(id: params[:recipient_id].to_i)
      raise Discourse::NotFound unless recipient

      eligibility =
        PracticeInvitationEligibility.new(
          sender: current_user,
          recipient: recipient
        )
      reason = eligibility.unavailable_reason(require_profile: false)
      if reason == :trust_level
        return render_invitation_error(:trust_level, status: 403)
      end
      return render_invitation_error(:unavailable) if reason.present?

      tag, interest_name = resolve_invitation_topic(eligibility, recipient)
      return render_invitation_error(:unavailable) if interest_name.blank?

      if daily_limit_reached?
        return render_invitation_error(:daily_limit, status: 429)
      end
      return render_invitation_error(:duplicate) if pending_pair?(recipient)

      RateLimiter.new(
        current_user,
        "where-is-my-friends-practice-invitation",
        daily_limit,
        1.day
      ).performed!

      filtered_safety_items =
        Array(params[:safety_items])
          .map(&:to_s)
          .select do |item|
            WhereIsMyFriendsPracticeInvitation::VALID_SAFETY_ITEMS.include?(
              item
            )
          end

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
            safety_items: filtered_safety_items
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
      return render_invitation_error(:invalid_state) unless invitation.pending?

      invitation.with_lock do
        unless invitation.pending?
          return render_invitation_error(:invalid_state)
        end
        eligibility =
          PracticeInvitationEligibility.new(
            sender: invitation.sender,
            recipient: invitation.recipient
          )
        unless eligibility.communication_available?
          return render_invitation_error(:private_messages_unavailable)
        end

        channel_id, pm_topic_id =
          create_accepted_conversation!(invitation, eligibility)
        if channel_id.nil? && pm_topic_id.nil?
          return render_invitation_error(:private_messages_unavailable)
        end

        invitation.update!(
          status: "accepted",
          responded_at: Time.current,
          chat_channel_id: channel_id,
          pm_topic_id: pm_topic_id
        )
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
        WhereIsMyFriendsPracticeInvitation.find_by!(
          id: params[:id],
          sender_id: current_user.id
        )
      updated = false
      invitation.with_lock do
        if invitation.pending?
          invitation.cancel!
          updated = true
        end
      end
      return render_invitation_error(:invalid_state) unless updated

      mark_notification_read_for_user(
        invitation,
        user_id: invitation.recipient_id
      )
      render json: { invitation: serialize(invitation) }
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
        tag =
          eligibility.common_interests.find do |interest|
            interest.id == params[:tag_id].to_i
          end
        return nil, nil unless tag

        [tag, tag.name]
      elsif params[:starter_key].present?
        starter_key = params[:starter_key].to_s
        if WhereIsMyFriendsPracticeInvitation::STARTER_TOPICS.exclude?(
             starter_key
           )
          return nil, nil
        end

        label =
          I18n.t(
            "where_is_my_friends.practice_invitations.starters.#{starter_key}",
            locale: recipient.effective_locale
          )
        [nil, label]
      else
        [nil, nil]
      end
    end

    def create_accepted_conversation!(invitation, eligibility)
      if eligibility.chat_dm_available?
        channel_id = create_chat_dm!(invitation)
        return channel_id, nil if channel_id.present?
      end

      if eligibility.pm_available?
        post = create_pm!(invitation)
        return nil, post.topic_id if post&.topic_id.present?
      end

      [nil, nil]
    end

    def create_chat_dm!(invitation)
      user_guardian = Guardian.new(current_user)
      channel_result =
        ::Chat::CreateDirectMessageChannel.call(
          guardian: user_guardian,
          params: {
            target_usernames: [invitation.sender.username],
            upsert: true
          }
        )
      channel = channel_result&.channel
      return nil unless channel_result&.success? && channel

      message_result =
        ::Chat::CreateMessage.call(
          guardian: user_guardian,
          params: {
            chat_channel_id: channel.id,
            message:
              invitation.response_message(locale: current_user.effective_locale)
          }
        )
      return nil unless message_result&.success?

      channel.id
    rescue StandardError => e
      Rails.logger.warn(
        "WhereIsMyFriends Chat DM fallback for invitation #{invitation.id}: #{e.class}"
      )
      nil
    end

    def create_pm!(invitation)
      PostCreator.create!(
        current_user,
        archetype: Archetype.private_message,
        target_usernames: invitation.sender.username,
        title:
          I18n.t(
            "where_is_my_friends.practice_invitations.pm_title",
            interest: invitation.interest_name,
            locale: current_user.effective_locale
          ),
        raw: invitation.response_message(locale: current_user.effective_locale)
      )
    end

    def starter_topics_payload
      WhereIsMyFriendsPracticeInvitation::STARTER_TOPICS.map do |key|
        {
          key: key,
          name:
            I18n.t(
              "where_is_my_friends.practice_invitations.starters.#{key}",
              locale: current_user.effective_locale
            )
        }
      end
    end

    def incoming_invitation
      WhereIsMyFriendsPracticeInvitation.find_by!(
        id: params[:id],
        recipient_id: current_user.id
      )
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

    def daily_limit_reached?
      WhereIsMyFriendsPracticeInvitation.where(
        sender_id: current_user.id,
        created_at: 1.day.ago..
      ).count >= daily_limit
    end

    def pending_pair?(recipient)
      WhereIsMyFriendsPracticeInvitation
        .where(status: "pending")
        .where(
          "(sender_id = :sender AND recipient_id = :recipient) OR " \
            "(sender_id = :recipient AND recipient_id = :sender)",
          sender: current_user.id,
          recipient: recipient.id
        )
        .exists?
    end

    def proposed_at
      return if params[:proposed_at].blank?

      value = Time.zone.parse(params[:proposed_at].to_s)
      if value.blank? || value < 5.minutes.ago || value > 1.year.from_now
        raise ArgumentError
      end

      value
    end

    def create_notification(invitation)
      Notification.create!(
        user: invitation.recipient,
        notification_type: Notification.types[:custom],
        data: {
          title: "where_is_my_friends.practice_invitations.notification_title",
          message:
            "where_is_my_friends.practice_invitations.notification_message",
          display_username: invitation.sender.username,
          username: invitation.sender.username,
          user_id: invitation.sender.id,
          user_avatar_template: invitation.sender.avatar_template,
          topic_title:
            invitation.preset_message(
              locale: invitation.recipient.effective_locale
            ),
          action_url: "/where-is-my-friends/interests",
          practice_invitation_id: invitation.id
        }.to_json
      )
    end

    def create_accepted_notification(invitation)
      Notification.create!(
        user: invitation.sender,
        notification_type: Notification.types[:custom],
        data: {
          title:
            "where_is_my_friends.practice_invitations.accepted_notification_title",
          message:
            "where_is_my_friends.practice_invitations.accepted_notification_message",
          display_username: invitation.recipient.username,
          username: invitation.recipient.username,
          user_id: invitation.recipient.id,
          user_avatar_template: invitation.recipient.avatar_template,
          topic_title: invitation.interest_name,
          action_url:
            invitation.conversation_url || "/where-is-my-friends/interests",
          practice_invitation_id: invitation.id
        }.to_json
      )
    rescue StandardError
      # Notification must not block acceptance.
    end

    def mark_notification_read(invitation)
      mark_notification_read_for_user(invitation, user_id: current_user.id)
    end

    def mark_notification_read_for_user(invitation, user_id:)
      Notification
        .where(
          user_id: user_id,
          notification_type: Notification.types[:custom],
          read: false
        )
        .where(
          "data::jsonb ->> 'practice_invitation_id' = ?",
          invitation.id.to_s
        )
        .update_all(read: true, updated_at: Time.current)
    end

    def serialize_many(scope)
      scope.map { |invitation| serialize(invitation) }
    end

    def serialize(invitation)
      {
        id: invitation.id,
        status: invitation.status,
        sender: serialize_user(invitation.sender),
        recipient: serialize_user(invitation.recipient),
        interest: {
          id: invitation.tag_id,
          name: invitation.interest_name
        },
        proposed_at: invitation.proposed_at,
        note: invitation.note,
        safety_items: Array(invitation.safety_items),
        preset_message:
          invitation.preset_message(locale: current_user.effective_locale),
        responded_at: invitation.responded_at,
        pm_topic_id: invitation.pm_topic_id,
        chat_channel_id: invitation.chat_channel_id,
        pm_url:
          ("/t/#{invitation.pm_topic_id}" if invitation.pm_topic_id.present?),
        conversation_url: invitation.conversation_url,
        created_at: invitation.created_at
      }
    end

    def serialize_user(user)
      { id: user.id, username: user.username, name: user.name }
    end

    def serialize_tag(tag)
      { id: tag.id, name: tag.name }
    end

    def render_invitation_error(reason, status: 422)
      render_json_error(
        I18n.t("where_is_my_friends.practice_invitations.errors.#{reason}"),
        status: status
      )
    end
  end
end
