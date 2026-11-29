# frozen_string_literal: true

require_relative "base"

module WhereIsMyFriends
  class NextAction
    module Evaluators
      class AcceptedConversation < Base
        FOLLOW_UP_WINDOW = 7.days
        MAX_ACCEPTED_INVITATIONS = 10

        def evaluate
          url = accepted_conversation_url
          return unless url

          action(
            :continue_conversation,
            primary_kind: :open_conversation,
            primary_url: url
          )
        end

        def accepted_conversation_topic_id
          invitation = next_unreplied_invitation
          invitation&.pm_topic_id
        end

        def accepted_conversation_url
          invitation = next_unreplied_invitation
          invitation&.conversation_url
        end

        private

        def next_unreplied_invitation
          return unless invitation_actions_enabled?

          invitations =
            WhereIsMyFriendsPracticeInvitation
              .select(:id, :pm_topic_id, :chat_channel_id, :responded_at)
              .where(
                sender_id: user.id,
                status: "accepted",
                responded_at: (as_of - FOLLOW_UP_WINDOW)..as_of
              )
              .where("pm_topic_id IS NOT NULL OR chat_channel_id IS NOT NULL")
              .order(responded_at: :desc, id: :desc)
              .limit(MAX_ACCEPTED_INVITATIONS)
              .to_a
          return if invitations.empty?

          visible_pm_ids = visible_pm_topic_ids(invitations)
          visible_chat_ids = visible_chat_channel_ids(invitations)
          replied_ids = sender_reply_invitation_ids(invitations)

          invitations.find do |invitation|
            next if replied_ids.include?(invitation.id)

            if invitation.chat_channel_id.present?
              visible_chat_ids.include?(invitation.chat_channel_id)
            else
              visible_pm_ids.include?(invitation.pm_topic_id)
            end
          end
        end

        def visible_pm_topic_ids(invitations)
          pm_ids = invitations.filter_map(&:pm_topic_id)
          return Set.new if pm_ids.empty?

          Topic
            .where(
              id: pm_ids,
              archetype: Archetype.private_message,
              visible: true,
              deleted_at: nil
            )
            .private_messages_for_user(user)
            .pluck(:id)
            .to_set
        end

        def visible_chat_channel_ids(invitations)
          channel_ids = invitations.filter_map(&:chat_channel_id)
          if channel_ids.empty? || !SiteSetting.chat_enabled ||
               !defined?(::Chat::Channel)
            return Set.new
          end

          ::Chat::Channel
            .joins(:user_chat_channel_memberships)
            .where(
              id: channel_ids,
              deleted_at: nil,
              user_chat_channel_memberships: {
                user_id: user.id,
                following: true
              }
            )
            .pluck(:id)
            .to_set
        end

        def sender_reply_invitation_ids(invitations)
          invitation_table = WhereIsMyFriendsPracticeInvitation.table_name
          pm_ids =
            invitations.filter_map { |inv| inv.id if inv.pm_topic_id.present? }
          pm_replied =
            if pm_ids.empty?
              []
            else
              Post
                .joins(
                  "INNER JOIN #{invitation_table} ON " \
                    "#{invitation_table}.pm_topic_id = posts.topic_id"
                )
                .where(invitation_table => { id: pm_ids })
                .where(
                  user_id: user.id,
                  post_type: Post.types[:regular],
                  deleted_at: nil,
                  hidden: false,
                  post_number: 2..
                )
                .where("posts.created_at > #{invitation_table}.responded_at")
                .where("posts.created_at <= ?", as_of)
                .distinct
                .pluck(Arel.sql("#{invitation_table}.id"))
            end

          chat_ids =
            invitations.filter_map do |inv|
              inv.id if inv.chat_channel_id.present?
            end
          chat_replied =
            if chat_ids.empty? || !defined?(::Chat::Message)
              []
            else
              ::Chat::Message
                .joins(
                  "INNER JOIN #{invitation_table} ON " \
                    "#{invitation_table}.chat_channel_id = chat_messages.chat_channel_id"
                )
                .where(invitation_table => { id: chat_ids })
                .where(user_id: user.id, deleted_at: nil)
                .where(
                  "chat_messages.created_at > #{invitation_table}.responded_at"
                )
                .where("chat_messages.created_at <= ?", as_of)
                .distinct
                .pluck(Arel.sql("#{invitation_table}.id"))
            end

          (pm_replied + chat_replied).to_set
        end
      end
    end
  end
end
