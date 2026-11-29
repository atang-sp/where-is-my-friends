# frozen_string_literal: true

module WhereIsMyFriends
  class PracticeInvitationEligibility
    CONTRIBUTION_WINDOW = 50

    def initialize(
      sender:,
      recipient:,
      preloaded_sender_profile: nil,
      preloaded_recipient_profile: nil,
      preloaded_sender_interest_ids: nil,
      preloaded_visible_sender_interests: nil,
      preloaded_contribution_topics: nil,
      preloaded_recipient_contributed_topic_ids: nil,
      preloaded_blocked: nil
    )
      @sender = sender
      @recipient = recipient
      @guardian = Guardian.new(sender)
      @member_selection =
        ViewerAwareMemberSelection.new(viewer: sender, guardian: @guardian)
      @sender_profile = preloaded_sender_profile if preloaded_sender_profile
      if preloaded_recipient_profile
        @recipient_profile = preloaded_recipient_profile
      end
      if preloaded_sender_interest_ids
        @sender_interest_ids = preloaded_sender_interest_ids
      end
      if preloaded_visible_sender_interests
        @visible_sender_interests_array = preloaded_visible_sender_interests
      end
      if preloaded_contribution_topics
        @visible_contribution_topics = preloaded_contribution_topics
      end
      if preloaded_recipient_contributed_topic_ids
        @preloaded_recipient_contributed_topic_ids =
          preloaded_recipient_contributed_topic_ids
      end
      @preloaded_blocked = preloaded_blocked
    end

    def self.bulk_common_interests(sender:, recipients:)
      bulk_availability(
        sender: sender,
        recipients: recipients
      ).transform_values { |entry| entry[:common_interests] }
    end

    def self.bulk_availability(sender:, recipients:)
      recipients = Array(recipients).compact
      return {} if recipients.empty?

      recipient_ids = recipients.map(&:id).uniq
      all_user_ids = ([sender.id] + recipient_ids).uniq

      profiles =
        WhereIsMyFriendsInterestProfile
          .where(user_id: all_user_ids)
          .includes(:interests)
          .index_by(&:user_id)
      sender_profile = profiles[sender.id]
      sender_interest_ids =
        sender_profile ? sender_profile.interests.map(&:tag_id) : []

      guardian = Guardian.new(sender)
      visible_sender_interests =
        if sender_interest_ids.present?
          DiscourseTagging
            .visible_tags(guardian)
            .where(id: sender_interest_ids)
            .order(:name)
            .to_a
        else
          []
        end

      contribution_topics =
        if sender_profile&.state == "complete" && visible_sender_interests.any?
          TopicQuery
            .new(
              sender,
              per_page: CONTRIBUTION_WINDOW,
              tags: visible_sender_interests.map(&:name)
            )
            .list_latest
            .topics
        else
          []
        end

      contributed_by_user =
        if contribution_topics.any?
          Post
            .where(
              user_id: recipient_ids,
              topic_id: contribution_topics.map(&:id),
              post_type: Post.types[:regular],
              deleted_at: nil,
              hidden: false
            )
            .pluck(:user_id, :topic_id)
            .group_by(&:first)
            .transform_values { |rows| rows.map(&:last).to_set }
        else
          {}
        end

      blocked_ids =
        bulk_blocked_user_ids(sender: sender, target_ids: recipient_ids)

      recipients.each_with_object({}) do |recipient, result|
        eligibility =
          new(
            sender: sender,
            recipient: recipient,
            preloaded_sender_profile: sender_profile,
            preloaded_recipient_profile: profiles[recipient.id],
            preloaded_sender_interest_ids: sender_interest_ids,
            preloaded_visible_sender_interests: visible_sender_interests,
            preloaded_contribution_topics: contribution_topics,
            preloaded_recipient_contributed_topic_ids:
              contributed_by_user[recipient.id] || Set.new,
            preloaded_blocked: blocked_ids.include?(recipient.id)
          )
        result[recipient.id] = {
          can_invite: eligibility.can_invite?,
          common_interests: eligibility.common_interests,
          channel_mode: eligibility.preferred_channel_mode
        }
      end
    end

    def self.bulk_blocked_user_ids(sender:, target_ids:)
      return Set.new if target_ids.empty?

      muted =
        MutedUser.where(user_id: sender.id, muted_user_id: target_ids).pluck(
          :muted_user_id
        )
      muted.concat(
        MutedUser.where(user_id: target_ids, muted_user_id: sender.id).pluck(
          :user_id
        )
      )
      ignored =
        IgnoredUser
          .where(user_id: sender.id, ignored_user_id: target_ids)
          .where("expiring_at > ?", Time.current)
          .pluck(:ignored_user_id)
      ignored.concat(
        IgnoredUser
          .where(user_id: target_ids, ignored_user_id: sender.id)
          .where("expiring_at > ?", Time.current)
          .pluck(:user_id)
      )
      (muted + ignored).to_set
    end
    private_class_method :bulk_blocked_user_ids

    def available?
      unavailable_reason(require_profile: true).nil?
    end

    def can_invite?
      unavailable_reason(require_profile: false).nil?
    end

    def communication_available?
      feature_enabled? && sender_available? && recipient_available? &&
        !blocked_relationship? && channel_available?
    end

    def chat_dm_available?
      return false unless SiteSetting.chat_enabled
      return false unless defined?(::Chat::CreateDirectMessageChannel)
      return false unless @guardian.respond_to?(:can_create_direct_message?)

      recipient_guardian = Guardian.new(@recipient)
      @guardian.can_chat? && @guardian.can_create_direct_message? &&
        @guardian.allowing_direct_messages? &&
        @guardian.recipient_can_chat?(@recipient) &&
        @guardian.recipient_allows_direct_messages?(@recipient) &&
        recipient_guardian.can_chat? &&
        recipient_guardian.can_create_direct_message? &&
        recipient_guardian.allowing_direct_messages? &&
        recipient_guardian.recipient_can_chat?(@sender) &&
        recipient_guardian.recipient_allows_direct_messages?(@sender) &&
        communication_allowed?(@sender, @recipient) &&
        communication_allowed?(@recipient, @sender)
    rescue StandardError
      false
    end

    def pm_available?
      @guardian.can_send_private_message?(@recipient) &&
        Guardian.new(@recipient).can_send_private_message?(@sender) &&
        communication_allowed?(@sender, @recipient) &&
        communication_allowed?(@recipient, @sender)
    end

    def preferred_channel_mode
      return "chat" if chat_dm_available?
      return "pm" if pm_available?

      nil
    end

    def unavailable_reason(require_profile: true)
      return :feature_disabled unless feature_enabled?
      return :self_invitation if @sender.id == @recipient.id
      return :participant_unavailable unless sender_available?
      return :trust_level if @sender.trust_level < minimum_trust_level
      return :recipient_unavailable unless recipient_available?
      return :recipient_opted_out unless recipient_accepts_invitations?
      return :blocked if blocked_relationship?
      return :private_messages_unavailable unless channel_available?

      if require_profile && sender_profile&.state != "complete"
        return :profile_incomplete
      end

      nil
    end

    def common_interests
      return [] unless available?

      ids = public_common_interest_ids | contribution_interest_ids
      return [] if ids.empty?

      visible_sender_interests_list.select { |tag| ids.include?(tag.id) }
    end

    def public_common_interests
      return [] unless available?

      ids = public_common_interest_ids
      return [] if ids.empty?

      visible_sender_interests_list.select { |tag| ids.include?(tag.id) }
    end

    private

    def feature_enabled?
      SiteSetting.where_is_my_friends_enabled &&
        SiteSetting.where_is_my_friends_practice_invitations_enabled
    end

    def channel_available?
      chat_dm_available? || pm_available?
    end

    def minimum_trust_level
      SiteSetting.where_is_my_friends_practice_invitation_min_trust_level
    end

    def sender_profile
      return @sender_profile if defined?(@sender_profile)

      @sender_profile =
        WhereIsMyFriendsInterestProfile.find_by(user_id: @sender.id)
    end

    def recipient_profile
      return @recipient_profile if defined?(@recipient_profile)

      @recipient_profile =
        WhereIsMyFriendsInterestProfile.find_by(user_id: @recipient.id)
    end

    def recipient_available?
      @member_selection.visible?(@recipient)
    end

    def sender_available?
      @member_selection.account_eligible?(@sender)
    end

    def recipient_accepts_invitations?
      @recipient.user_option.where_is_my_friends_accept_practice_invitations?
    end

    def communication_allowed?(actor, target)
      UserCommScreener
        .new(acting_user: actor, target_user_ids: [target.id])
        .preventing_actor_communication
        .exclude?(target.id)
    end

    def blocked_relationship?
      return @preloaded_blocked unless @preloaded_blocked.nil?

      ids = [@sender.id, @recipient.id]
      pair_sql =
        "(user_id = :sender AND muted_user_id = :recipient) OR " \
          "(user_id = :recipient AND muted_user_id = :sender)"
      muted =
        MutedUser.where(
          pair_sql,
          sender: @sender.id,
          recipient: @recipient.id
        ).exists?
      return true if muted

      ignored_pair_sql =
        "(user_id = :sender AND ignored_user_id = :recipient) OR " \
          "(user_id = :recipient AND ignored_user_id = :sender)"
      IgnoredUser
        .where(ignored_pair_sql, sender: ids.first, recipient: ids.last)
        .where("expiring_at > ?", Time.current)
        .exists?
    end

    def public_common_interest_ids
      profile = recipient_profile
      return [] unless profile&.state == "complete"
      return [] unless profile.show_interests_publicly?

      recipient_ids =
        if profile.association(:interests).loaded?
          profile.interests.map(&:tag_id)
        else
          profile.interests.pluck(:tag_id)
        end
      sender_interest_ids & recipient_ids
    end

    def contribution_interest_ids
      profile = recipient_profile
      return [] unless profile&.state == "complete" && profile.recommendable?

      topic_ids = visible_contribution_topics.map(&:id)
      return [] if topic_ids.empty?

      contributed_topic_ids =
        if @preloaded_recipient_contributed_topic_ids
          @preloaded_recipient_contributed_topic_ids
        else
          Post
            .where(
              user_id: @recipient.id,
              topic_id: topic_ids,
              post_type: Post.types[:regular],
              deleted_at: nil,
              hidden: false
            )
            .pluck(:topic_id)
            .uniq
        end

      visible_contribution_topics
        .select { |topic| contributed_topic_ids.include?(topic.id) }
        .flat_map(&:tags)
        .map(&:id)
        .uniq & sender_interest_ids
    end

    def visible_contribution_topics
      if defined?(@visible_contribution_topics)
        return @visible_contribution_topics
      end

      @visible_contribution_topics =
        begin
          names = visible_sender_interests_list.map(&:name)
          if names.empty?
            []
          else
            TopicQuery
              .new(@sender, per_page: CONTRIBUTION_WINDOW, tags: names)
              .list_latest
              .topics
          end
        end
    end

    def sender_interest_ids
      return @sender_interest_ids if defined?(@sender_interest_ids)

      @sender_interest_ids =
        (sender_profile ? sender_profile.interests.pluck(:tag_id) : [])
    end

    def visible_sender_interests_list
      if defined?(@visible_sender_interests_array)
        return @visible_sender_interests_array
      end

      @visible_sender_interests_array =
        if sender_interest_ids.present?
          DiscourseTagging
            .visible_tags(@guardian)
            .where(id: sender_interest_ids)
            .order(:name)
            .to_a
        else
          []
        end
    end
  end
end
