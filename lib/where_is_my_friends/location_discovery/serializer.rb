# frozen_string_literal: true

module WhereIsMyFriends
  class LocationDiscovery
    class Serializer
      def initialize(user:, guardian:, origin:, filters_helper:)
        @user = user
        @guardian = guardian
        @origin = origin
        @filters_helper = filters_helper
      end

      def serialize_all(locations:, cf_raw_map:, cf_map:, viewer_raw_cf:)
        user_ids = locations.map(&:user_id)
        users_list = locations.map(&:user)

        level_map = load_community_levels(user_ids)
        role_map = load_interaction_roles(user_ids, cf_map)
        public_interests_map = load_public_interests(user_ids)
        invitation_map = load_invitation_availability(users_list)
        latest_dynamics_map = load_latest_dynamics(user_ids)
        user_tags_map = load_user_tags(users_list)

        locations.map do |location|
          uid = location.user_id
          invite_info = invitation_map[uid] || {}
          UserLocationSerializer.new(
            {
              user: location.user,
              location: location,
              origin: @origin,
              custom_field_values: cf_map[uid] || {},
              mutual_intent_match:
                @filters_helper.mutual_intent_match?(viewer_raw_cf, cf_raw_map[uid] || {}),
              community_level: level_map[uid],
              role_key: role_map[uid],
              public_interests: public_interests_map[uid] || [],
              invitation_interests: invite_info[:common_interests] || [],
              can_invite: !!invite_info[:can_invite],
              channel_mode: invite_info[:channel_mode],
              latest_dynamic: latest_dynamics_map[uid],
              user_tags: user_tags_map[uid] || [],
            },
            root: false,
            scope: @guardian,
          )
        end
      end

      private

      def load_public_interests(user_ids)
        return {} if user_ids.empty?
        return {} unless SiteSetting.where_is_my_friends_interest_onboarding_enabled

        profiles =
          WhereIsMyFriendsInterestProfile
            .where(user_id: user_ids, personalization_enabled: true, show_interests_publicly: true)
            .where.not(completed_at: nil)
            .includes(:interests)
            .to_a
        return {} if profiles.empty?

        tag_ids = profiles.flat_map { |p| p.interests.map(&:tag_id) }.uniq
        return {} if tag_ids.empty?

        visible_tags = DiscourseTagging.visible_tags(@guardian).where(id: tag_ids).index_by(&:id)

        profiles.each_with_object({}) do |profile, map|
          map[profile.user_id] = profile.interests.filter_map do |interest|
            tag = visible_tags[interest.tag_id]
            { id: tag.id, name: tag.name } if tag
          end
        end
      rescue StandardError
        {}
      end

      def load_invitation_availability(users)
        return {} if users.empty?
        return {} unless SiteSetting.where_is_my_friends_practice_invitations_enabled

        PracticeInvitationEligibility.bulk_availability(sender: @user, recipients: users)
      rescue StandardError
        {}
      end

      def load_latest_dynamics(user_ids)
        return {} if user_ids.empty?
        return {} unless SiteSetting.where_is_my_friends_dynamics_enabled
        return {} unless SiteSetting.where_is_my_friends_dynamics_member_preview_enabled

        DynamicFeed.new(viewer: @user, guardian: @guardian).latest_by_user_ids(user_ids)
      rescue Discourse::NotFound, StandardError
        {}
      end

      def load_user_tags(users)
        return {} if users.empty? || !UserTagVisibility.feature_enabled?

        UserTagVisibility.bulk_public_tags_for(users, viewer: @user)
      rescue StandardError
        {}
      end

      def load_community_levels(user_ids)
        return {} if user_ids.empty?
        unless defined?(::DiscourseCommunityLevels::GamificationScoreProvider) &&
                 defined?(::DiscourseCommunityLevels::SerializerHelpers) &&
                 DiscourseCommunityLevels::SerializerHelpers.enabled?
          return {}
        end

        scores = DiscourseCommunityLevels::GamificationScoreProvider.scores_for(user_ids)
        user_ids.each_with_object({}) do |uid, map|
          map[uid] = DiscourseCommunityLevels::SerializerHelpers.public_level_payload(
            scores[uid].to_i,
          )
        end
      rescue StandardError
        {}
      end

      def load_interaction_roles(user_ids, cf_map = {})
        return {} if user_ids.empty?

        role_map = {}

        user_ids.each do |uid|
          cfs = cf_map[uid]
          if cfs.is_a?(Hash)
            val = cfs.values.find { |v| UserLocationSerializer.map_role_value(v).present? }
            role_map[uid] = UserLocationSerializer.map_role_value(val) if val.present?
          end
        end

        missing_ids = user_ids.reject { |uid| role_map[uid].present? }
        if missing_ids.any? && defined?(WhereIsMyFriendsUserInterest)
          WhereIsMyFriendsUserInterest
            .where(user_id: missing_ids)
            .joins(:tag)
            .pluck(:user_id, "tags.name")
            .each do |uid, tname|
              next if role_map[uid].present?

              mapped = UserLocationSerializer.map_role_value(tname)
              role_map[uid] = mapped if mapped.present?
            end
        end

        role_map
      rescue StandardError
        {}
      end
    end
  end
end
