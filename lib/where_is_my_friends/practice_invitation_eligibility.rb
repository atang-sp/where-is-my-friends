# frozen_string_literal: true

module WhereIsMyFriends
  class PracticeInvitationEligibility
    CONTRIBUTION_WINDOW = 50

    BulkContext =
      Data.define(
        :guardian,
        :member_selection,
        :sender_profile,
        :profiles,
        :sender_interest_ids,
        :visible_sender_interests,
        :contribution_topics,
        :contributed_by_user,
        :blocked_ids,
        :blocked_by_recipients,
        :sender_blocks_all_pms,
        :sender_blocked_recipients,
        :sender_can_send_pm,
        :recipient_pm_allowed_ids,
        :sender_can_chat_dm,
        :recipient_chat_allowed_ids,
        :recipient_dm_allowed_ids,
      ) do
        def self.build(sender:, recipients:)
          recipient_ids = recipients.map(&:id).uniq
          all_user_ids = ([sender.id] + recipient_ids).uniq

          profiles =
            WhereIsMyFriendsInterestProfile
              .where(user_id: all_user_ids)
              .includes(:interests)
              .index_by(&:user_id)
          sender_profile = profiles[sender.id]
          sender_interest_ids = sender_profile ? sender_profile.interests.map(&:tag_id) : []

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
                  tags: visible_sender_interests.map(&:name),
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
                  hidden: false,
                )
                .pluck(:user_id, :topic_id)
                .group_by(&:first)
                .transform_values { |rows| rows.map(&:last).to_set }
            else
              {}
            end

          blocked_ids = bulk_blocked_user_ids(sender: sender, target_ids: recipient_ids)
          member_selection =
            ViewerAwareMemberSelection.new(
              viewer: sender,
              guardian: guardian,
              blocked_user_ids: blocked_ids
            )

          screener = UserCommScreener.new(acting_user: sender, target_user_ids: recipient_ids)
          blocked_by_recipients = screener.preventing_actor_communication.to_set
          sender_blocks_all_pms = screener.actor_disallowing_all_pms?
          sender_blocked_recipients = screener.actor_preventing_communication.to_set

          sender_can_send_pm = guardian.can_send_private_messages?
          recipient_pm_allowed_ids =
            bulk_group_member_ids(recipient_ids, SiteSetting.personal_message_enabled_groups_map)

          chat_dm_ready =
            SiteSetting.chat_enabled && defined?(::Chat::CreateDirectMessageChannel) &&
              guardian.respond_to?(:can_create_direct_message?)
          sender_can_chat_dm =
            chat_dm_ready && guardian.can_chat? && guardian.can_create_direct_message? &&
              guardian.allowing_direct_messages?
          recipient_chat_allowed_ids =
            chat_dm_ready ? bulk_group_member_ids(recipient_ids, Chat.allowed_group_ids) : Set.new
          recipient_dm_allowed_ids =
            if chat_dm_ready
              bulk_group_member_ids(recipient_ids, SiteSetting.direct_message_enabled_groups_map)
            else
              Set.new
            end

          new(
            guardian: guardian,
            member_selection: member_selection,
            sender_profile: sender_profile,
            profiles: profiles,
            sender_interest_ids: sender_interest_ids,
            visible_sender_interests: visible_sender_interests,
            contribution_topics: contribution_topics,
            contributed_by_user: contributed_by_user,
            blocked_ids: blocked_ids,
            blocked_by_recipients: blocked_by_recipients,
            sender_blocks_all_pms: sender_blocks_all_pms,
            sender_blocked_recipients: sender_blocked_recipients,
            sender_can_send_pm: sender_can_send_pm,
            recipient_pm_allowed_ids: recipient_pm_allowed_ids,
            sender_can_chat_dm: sender_can_chat_dm,
            recipient_chat_allowed_ids: recipient_chat_allowed_ids,
            recipient_dm_allowed_ids: recipient_dm_allowed_ids,
          )
        end

        def self.bulk_group_member_ids(user_ids, group_ids)
          return Set.new if user_ids.empty? || group_ids.blank?
          return user_ids.to_set if group_ids.include?(Group::AUTO_GROUPS[:everyone])

          GroupUser.where(user_id: user_ids, group_id: group_ids).distinct.pluck(:user_id).to_set
        end

        def self.bulk_blocked_user_ids(sender:, target_ids:)
          return Set.new if target_ids.empty?

          muted =
            MutedUser.where(user_id: sender.id, muted_user_id: target_ids).pluck(:muted_user_id)
          muted.concat(
            MutedUser.where(user_id: target_ids, muted_user_id: sender.id).pluck(:user_id),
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
              .pluck(:user_id),
          )
          (muted + ignored).to_set
        end

        def recipient_profile_for(user_id)
          profiles[user_id]
        end

        def contributed_topic_ids_for(user_id)
          contributed_by_user[user_id] || Set.new
        end

        def blocked?(user_id)
          blocked_ids.include?(user_id)
        end

        def communication_allowed_from_sender?(recipient_id)
          blocked_by_recipients.exclude?(recipient_id)
        end

        def communication_allowed_to_sender?(recipient)
          recipient.staff? ||
            (!sender_blocks_all_pms && sender_blocked_recipients.exclude?(recipient.id))
        end

        def pm_available_with?(sender, recipient)
          sender_can_send_pm &&
            (recipient.is_system_user? || recipient_pm_allowed_ids.include?(recipient.id)) &&
            (
              sender.staff? ||
                (recipient.user_option.allow_private_messages && !recipient.suspended?)
            ) &&
            (
              recipient.staff? || (sender.user_option.allow_private_messages && !sender.suspended?)
            ) && (!sender.silenced? || recipient.staff?) &&
            (!recipient.silenced? || sender.staff?) &&
            communication_allowed_from_sender?(recipient.id) &&
            communication_allowed_to_sender?(recipient)
        end

        def chat_dm_available_with?(sender, recipient)
          sender_can_chat_dm && recipient.user_option.chat_enabled &&
            recipient.user_option.allow_private_messages &&
            recipient_chat_allowed_ids.include?(recipient.id) &&
            (recipient.staff? || recipient_dm_allowed_ids.include?(recipient.id)) &&
            (sender.staff? || !recipient.suspended?) && (recipient.staff? || !sender.suspended?) &&
            !blocked?(recipient.id) && communication_allowed_from_sender?(recipient.id) &&
            communication_allowed_to_sender?(recipient)
        end
      end

    def initialize(sender:, recipient:, bulk_context: nil)
      @sender = sender
      @recipient = recipient
      @bulk_context = bulk_context
      @guardian = bulk_context&.guardian || Guardian.new(sender)
      @member_selection =
        bulk_context&.member_selection ||
          ViewerAwareMemberSelection.new(viewer: sender, guardian: @guardian)
    end

    def self.bulk_common_interests(sender:, recipients:)
      bulk_availability(sender: sender, recipients: recipients).transform_values do |entry|
        entry[:common_interests]
      end
    end

    def self.bulk_availability(sender:, recipients:)
      recipients = Array(recipients).compact
      return {} if recipients.empty?

      bulk_context = BulkContext.build(sender: sender, recipients: recipients)

      recipients.each_with_object({}) do |recipient, result|
        eligibility = new(sender: sender, recipient: recipient, bulk_context: bulk_context)
        result[recipient.id] = {
          can_invite: eligibility.can_invite?,
          common_interests: eligibility.common_interests,
          channel_mode: eligibility.preferred_channel_mode,
        }
      end
    end

    def available?
      unavailable_reason(require_profile: true).nil?
    end

    def can_invite?
      unavailable_reason(require_profile: false).nil?
    end

    def communication_available?
      feature_enabled? && sender_available? && recipient_available? && !blocked_relationship? &&
        channel_available?
    end

    def chat_dm_available?
      return @chat_dm_available if defined?(@chat_dm_available)

      @chat_dm_available = compute_chat_dm_available?
    end

    def pm_available?
      return @pm_available if defined?(@pm_available)

      @pm_available =
        if @bulk_context && !@sender.bot? && !@recipient.bot?
          @bulk_context.pm_available_with?(@sender, @recipient)
        else
          @guardian.can_send_private_message?(@recipient) &&
            Guardian.new(@recipient).can_send_private_message?(@sender) &&
            communication_allowed?(@sender, @recipient) &&
            communication_allowed?(@recipient, @sender)
        end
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

      return :profile_incomplete if require_profile && sender_profile&.state != "complete"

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

    def compute_chat_dm_available?
      return false unless SiteSetting.chat_enabled
      return false unless defined?(::Chat::CreateDirectMessageChannel)
      return false unless @guardian.respond_to?(:can_create_direct_message?)

      if @bulk_context && !@sender.bot? && !@recipient.bot?
        return @bulk_context.chat_dm_available_with?(@sender, @recipient)
      end

      recipient_guardian = Guardian.new(@recipient)
      @guardian.can_chat? && @guardian.can_create_direct_message? &&
        @guardian.allowing_direct_messages? && @guardian.recipient_can_chat?(@recipient) &&
        @guardian.recipient_allows_direct_messages?(@recipient) && recipient_guardian.can_chat? &&
        recipient_guardian.can_create_direct_message? &&
        recipient_guardian.allowing_direct_messages? &&
        recipient_guardian.recipient_can_chat?(@sender) &&
        recipient_guardian.recipient_allows_direct_messages?(@sender) &&
        communication_allowed?(@sender, @recipient) && communication_allowed?(@recipient, @sender)
    rescue StandardError
      false
    end

    def minimum_trust_level
      SiteSetting.where_is_my_friends_practice_invitation_min_trust_level
    end

    def sender_profile
      return @bulk_context.sender_profile if @bulk_context
      return @sender_profile if defined?(@sender_profile)

      @sender_profile = WhereIsMyFriendsInterestProfile.find_by(user_id: @sender.id)
    end

    def recipient_profile
      return @bulk_context.recipient_profile_for(@recipient.id) if @bulk_context
      return @recipient_profile if defined?(@recipient_profile)

      @recipient_profile = WhereIsMyFriendsInterestProfile.find_by(user_id: @recipient.id)
    end

    def recipient_available?
      return @recipient_available if defined?(@recipient_available)

      @recipient_available = @member_selection.visible?(@recipient)
    end

    def sender_available?
      return @sender_available if defined?(@sender_available)

      @sender_available = @member_selection.account_eligible?(@sender)
    end

    def recipient_accepts_invitations?
      return @recipient_accepts_invitations if defined?(@recipient_accepts_invitations)

      @recipient_accepts_invitations =
        @recipient.user_option.where_is_my_friends_accept_practice_invitations?
    end

    def communication_allowed?(actor, target)
      if @bulk_context
        if actor.id == @sender.id && target.id == @recipient.id
          return @bulk_context.communication_allowed_from_sender?(@recipient.id)
        end
        if actor.id == @recipient.id && target.id == @sender.id
          return @bulk_context.communication_allowed_to_sender?(@recipient)
        end
      end

      UserCommScreener
        .new(acting_user: actor, target_user_ids: [target.id])
        .preventing_actor_communication
        .exclude?(target.id)
    end

    def blocked_relationship?
      return @blocked_relationship if defined?(@blocked_relationship)

      @blocked_relationship = compute_blocked_relationship?
    end

    def compute_blocked_relationship?
      return @bulk_context.blocked?(@recipient.id) if @bulk_context

      ids = [@sender.id, @recipient.id]
      pair_sql =
        "(user_id = :sender AND muted_user_id = :recipient) OR " \
          "(user_id = :recipient AND muted_user_id = :sender)"
      muted = MutedUser.where(pair_sql, sender: @sender.id, recipient: @recipient.id).exists?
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
        if @bulk_context
          @bulk_context.contributed_topic_ids_for(@recipient.id)
        else
          Post
            .where(
              user_id: @recipient.id,
              topic_id: topic_ids,
              post_type: Post.types[:regular],
              deleted_at: nil,
              hidden: false,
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
      return @bulk_context.contribution_topics if @bulk_context
      return @visible_contribution_topics if defined?(@visible_contribution_topics)

      @visible_contribution_topics =
        begin
          names = visible_sender_interests_list.map(&:name)
          if names.empty?
            []
          else
            TopicQuery.new(@sender, per_page: CONTRIBUTION_WINDOW, tags: names).list_latest.topics
          end
        end
    end

    def sender_interest_ids
      return @bulk_context.sender_interest_ids if @bulk_context
      return @sender_interest_ids if defined?(@sender_interest_ids)

      @sender_interest_ids = (sender_profile ? sender_profile.interests.pluck(:tag_id) : [])
    end

    def visible_sender_interests_list
      return @bulk_context.visible_sender_interests if @bulk_context
      return @visible_sender_interests_array if defined?(@visible_sender_interests_array)

      @visible_sender_interests_array =
        if sender_interest_ids.present?
          DiscourseTagging.visible_tags(@guardian).where(id: sender_interest_ids).order(:name).to_a
        else
          []
        end
    end
  end
end
