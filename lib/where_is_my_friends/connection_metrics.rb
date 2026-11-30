# frozen_string_literal: true

module WhereIsMyFriends
  class ConnectionMetrics
    RESPONSE_WINDOW = 7.days

    def initialize(since:, as_of: Time.current)
      @since = since
      @as_of = as_of
    end

    def call
      invitations = invitation_scope.where(created_at: @since..@as_of).to_a
      accepted_invitations =
        invitation_scope.where(status: "accepted", responded_at: @since..@as_of).to_a
      @sender_follow_up_invitation_ids = sender_follow_up_invitation_ids(accepted_invitations)
      @completions_by_invitation_id = completion_counts_by_invitation_id(accepted_invitations)

      {
        as_of: @as_of.iso8601,
        seven_day_cutoff: (@as_of - RESPONSE_WINDOW).iso8601,
        privacy_threshold: AggregatePrivacy.threshold,
        by_source:
          WhereIsMyFriendsPracticeInvitation::SOURCES.index_with do |source|
            source_metrics(
              invitations.select { |invitation| invitation.source == source },
              accepted_invitations.select { |invitation| invitation.source == source },
            )
          end,
      }
    end

    private

    def invitation_scope
      WhereIsMyFriendsPracticeInvitation.select(
        :id,
        :source,
        :status,
        :sender_id,
        :recipient_id,
        :created_at,
        :responded_at,
        :pm_topic_id,
        :chat_channel_id,
      )
    end

    def source_metrics(invitations, accepted_invitations)
      relevant_invitations = (invitations + accepted_invitations).uniq(&:id)
      return limited if source_limited?(relevant_invitations)

      mature, in_progress =
        invitations.partition { |invitation| invitation.created_at <= @as_of - RESPONSE_WINDOW }

      {
        limited: false,
        window: window_metrics(invitations),
        response_cohort_7d: response_metrics(mature, in_progress),
        reciprocal_conversation_7d: reciprocal_metrics(accepted_invitations),
        completion_metrics: completion_metrics(accepted_invitations),
        channel_delivery: channel_delivery_metrics(accepted_invitations),
      }
    end

    def window_metrics(invitations)
      return limited if source_limited?(invitations)

      state_groups =
        WhereIsMyFriendsPracticeInvitation::STATUSES.index_with do |status|
          invitations.select { |invitation| status_at_as_of(invitation) == status }
        end
      responded =
        invitations.select do |invitation|
          invitation.responded_at.present? && invitation.responded_at <= @as_of
        end
      unresponded = invitations - responded
      breakdown_limited = atomic_breakdown_limited?(*state_groups.values, responded, unresponded)

      {
        invitations_sent: invitations.length,
        unique_senders: invitations.map(&:sender_id).uniq.length,
        unique_recipients: invitations.map(&:recipient_id).uniq.length,
        state_breakdown:
          if breakdown_limited
            limited
          else
            { limited: false, responded_at_present: responded.length }.merge(
              state_groups.transform_values(&:length).symbolize_keys,
            )
          end,
      }
    end

    def response_metrics(mature, in_progress)
      return limited if source_limited?(mature + in_progress)

      outcomes =
        %w[accepted declined ignored].index_with do |status|
          mature.select do |invitation|
            invitation.status == status && responded_within_window?(invitation)
          end
        end
      responded = outcomes.values.flatten
      unresolved = mature - responded
      late = late_responses(mature)
      if atomic_breakdown_limited?(mature, in_progress, *outcomes.values, unresolved, late)
        return limited
      end

      {
        limited: false,
        mature_invitations: mature.length,
        in_progress_invitations: in_progress.length,
        responded_within_7d: responded.length,
        accepted_within_7d: outcomes.fetch("accepted").length,
        declined_within_7d: outcomes.fetch("declined").length,
        ignored_within_7d: outcomes.fetch("ignored").length,
        unresolved_within_7d: unresolved.length,
        response_rate_7d: rate(responded.length, mature.length),
        acceptance_rate_of_mature_7d: rate(outcomes.fetch("accepted").length, mature.length),
        acceptance_rate_of_responded_7d: rate(outcomes.fetch("accepted").length, responded.length),
        median_response_seconds: median_response_seconds(responded),
        late_responses: late.length,
      }
    end

    def source_limited?(invitations)
      AggregatePrivacy.suppressed?(invitations.map(&:sender_id).uniq.length) ||
        AggregatePrivacy.suppressed?(invitations.map(&:recipient_id).uniq.length) ||
        AggregatePrivacy.suppressed?(participant_ids(invitations).length)
    end

    def reciprocal_metrics(invitations)
      accepted_with_pm =
        invitations.select do |invitation|
          invitation.pm_topic_id.present? || invitation.chat_channel_id.present?
        end
      accepted_without_pm = invitations - accepted_with_pm
      mature, in_progress =
        accepted_with_pm.partition do |invitation|
          invitation.responded_at <= @as_of - RESPONSE_WINDOW
        end
      without_pm_mature, without_pm_in_progress =
        accepted_without_pm.partition do |invitation|
          invitation.responded_at <= @as_of - RESPONSE_WINDOW
        end
      followed_up =
        mature.select { |invitation| @sender_follow_up_invitation_ids.include?(invitation.id) }
      without_follow_up = mature - followed_up
      return limited if source_limited?(invitations)
      if atomic_breakdown_limited?(
           mature,
           in_progress,
           without_pm_mature,
           without_pm_in_progress,
           followed_up,
           without_follow_up,
         )
        return limited
      end

      {
        limited: false,
        mature_accepted_invitations: mature.length,
        accepted_in_progress: in_progress.length,
        sender_followed_up_within_7d: followed_up.length,
        reciprocal_conversation_rate_7d: rate(followed_up.length, mature.length),
      }
    end

    def completion_metrics(invitations)
      return limited if source_limited?(invitations)

      completed, uncompleted =
        invitations.partition do |invitation|
          @completions_by_invitation_id.fetch(invitation.id, 0).positive?
        end
      mutually_completed, single_completed =
        completed.partition do |invitation|
          @completions_by_invitation_id.fetch(invitation.id, 0) >= 2
        end
      if atomic_breakdown_limited?(completed, uncompleted, single_completed, mutually_completed)
        return limited
      end

      {
        limited: false,
        accepted_invitations: invitations.length,
        completed_invitations: completed.length,
        mutually_completed_invitations: mutually_completed.length,
        completion_rate: rate(completed.length, invitations.length),
        mutual_completion_rate: rate(mutually_completed.length, invitations.length),
      }
    end

    def channel_delivery_metrics(invitations)
      return limited if source_limited?(invitations)

      chat_dm = invitations.select { |invitation| invitation.chat_channel_id.present? }
      pm_fallback =
        invitations.select do |invitation|
          invitation.chat_channel_id.blank? && invitation.pm_topic_id.present?
        end
      without_channel = invitations - chat_dm - pm_fallback
      return limited if atomic_breakdown_limited?(chat_dm, pm_fallback, without_channel)

      delivered_total = chat_dm.length + pm_fallback.length
      {
        limited: false,
        chat_dm_count: chat_dm.length,
        pm_fallback_count: pm_fallback.length,
        pm_fallback_rate: rate(pm_fallback.length, delivered_total),
      }
    end

    def completion_counts_by_invitation_id(invitations)
      return {} if invitations.empty?

      WhereIsMyFriendsPracticeCompletion
        .where(practice_invitation_id: invitations.map(&:id))
        .where("completed_at <= ?", @as_of)
        .group(:practice_invitation_id)
        .count
    end

    def sender_follow_up_invitation_ids(invitations)
      mature_invitations =
        invitations.select do |invitation|
          invitation.status == "accepted" &&
            (invitation.pm_topic_id.present? || invitation.chat_channel_id.present?) &&
            invitation.responded_at.present? && invitation.responded_at <= @as_of - RESPONSE_WINDOW
        end
      return Set.new if mature_invitations.empty?

      invitation_table = WhereIsMyFriendsPracticeInvitation.table_name
      pm_ids =
        mature_invitations.filter_map do |invitation|
          invitation.id if invitation.pm_topic_id.present?
        end
      pm_followed_up =
        if pm_ids.empty?
          []
        else
          Post
            .joins(
              "INNER JOIN #{invitation_table} ON " \
                "#{invitation_table}.pm_topic_id = posts.topic_id",
            )
            .where(invitation_table => { id: pm_ids })
            .where("posts.user_id = #{invitation_table}.sender_id")
            .where(post_type: Post.types[:regular], deleted_at: nil, hidden: false)
            .where("posts.post_number > 1")
            .where("posts.created_at > #{invitation_table}.responded_at")
            .where(
              "posts.created_at <= #{invitation_table}.responded_at + " \
                "INTERVAL '7 days'",
            )
            .where("posts.created_at <= ?", @as_of)
            .distinct
            .pluck(Arel.sql("#{invitation_table}.id"))
        end

      chat_ids =
        mature_invitations.filter_map do |invitation|
          invitation.id if invitation.chat_channel_id.present?
        end
      chat_followed_up =
        if chat_ids.empty? || !defined?(::Chat::Message)
          []
        else
          ::Chat::Message
            .joins(
              "INNER JOIN #{invitation_table} ON " \
                "#{invitation_table}.chat_channel_id = chat_messages.chat_channel_id",
            )
            .where(invitation_table => { id: chat_ids })
            .where("chat_messages.user_id = #{invitation_table}.sender_id")
            .where(deleted_at: nil)
            .where("chat_messages.created_at > #{invitation_table}.responded_at")
            .where(
              "chat_messages.created_at <= #{invitation_table}.responded_at + " \
                "INTERVAL '7 days'",
            )
            .where("chat_messages.created_at <= ?", @as_of)
            .distinct
            .pluck(Arel.sql("#{invitation_table}.id"))
        end

      (pm_followed_up + chat_followed_up).to_set
    end

    def atomic_breakdown_limited?(*groups)
      groups.any? do |group|
        group.present? && AggregatePrivacy.suppressed?(participant_ids(group).length)
      end
    end

    def participant_ids(invitations)
      invitations.flat_map { |invitation| [invitation.sender_id, invitation.recipient_id] }.uniq
    end

    def status_at_as_of(invitation)
      if invitation.responded_at.present? && invitation.responded_at > @as_of
        "pending"
      else
        invitation.status
      end
    end

    def responded_within_window?(invitation)
      invitation.responded_at.present? && invitation.responded_at <= @as_of &&
        invitation.responded_at <= invitation.created_at + RESPONSE_WINDOW
    end

    def late_responses(invitations)
      invitations.select do |invitation|
        %w[accepted declined ignored].include?(invitation.status) &&
          invitation.responded_at.present? && invitation.responded_at <= @as_of &&
          invitation.responded_at > invitation.created_at + RESPONSE_WINDOW
      end
    end

    def median_response_seconds(invitations)
      values =
        invitations.map { |invitation| (invitation.responded_at - invitation.created_at).to_i }.sort
      return if values.empty?

      middle = values.length / 2
      return values.fetch(middle) if values.length.odd?

      (values.fetch(middle - 1) + values.fetch(middle)) / 2.0
    end

    def rate(numerator, denominator)
      return 0.0 if denominator.zero?

      (numerator.to_f / denominator).round(4)
    end

    def limited
      { limited: true }
    end
  end
end
