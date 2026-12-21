# frozen_string_literal: true

module WhereIsMyFriends
  class CurrentContext < ActiveSupport::CurrentAttributes
    attribute :level_cache, :role_cache, :role_field_key
    attribute :invitation_eligibility_cache

    def self.level_map
      self.level_cache ||= {}
    end

    def self.role_map
      self.role_cache ||= {}
    end

    def self.resolved_role_field_key
      self.role_field_key ||=
        begin
          field =
            WhereIsMyFriends::FilterableFields.resolve.find do |candidate|
              candidate[:name] == "属性"
            end
          field ? field[:key] : "user_field_1"
        end
    end

    def self.invitation_eligibility(sender:, recipient:)
      self.invitation_eligibility_cache ||= {}
      key = [sender.id, recipient.id]
      self.invitation_eligibility_cache[key] ||=
        WhereIsMyFriends::PracticeInvitationEligibility.new(
          sender: sender,
          recipient: recipient
        )
    end
  end

  module AvatarFrameHelper
    class << self
      def preload_for_user_ids(user_ids)
        ids =
          Array(user_ids)
            .filter_map do |id|
              int = id.to_i
              int if int.positive?
            end
            .uniq
        return if ids.empty?

        preload_roles(ids)
        preload_community_levels(ids)
      end

      def community_level_for(user)
        return nil unless user
        user_id = user.is_a?(Hash) ? user[:id] : user.try(:id)
        return nil unless user_id
        unless defined?(::DiscourseCommunityLevels::GamificationScoreProvider) &&
                 defined?(::DiscourseCommunityLevels::SerializerHelpers) &&
                 DiscourseCommunityLevels::SerializerHelpers.enabled?
          return nil
        end

        if CurrentContext.level_map.key?(user_id)
          return CurrentContext.level_map[user_id]
        end

        scores =
          ::DiscourseCommunityLevels::GamificationScoreProvider.scores_for(
            [user_id]
          )
        CurrentContext.level_map[user_id] =
          ::DiscourseCommunityLevels::SerializerHelpers.public_level_payload(
            scores[user_id].to_i
          )
      rescue StandardError
        nil
      end

      def role_key_for(user)
        return nil unless user
        user_id = user.is_a?(Hash) ? user[:id] : user.try(:id)
        return nil unless user_id

        if CurrentContext.role_map.key?(user_id)
          return CurrentContext.role_map[user_id]
        end

        val =
          UserCustomField.where(
            user_id: user_id,
            name: CurrentContext.resolved_role_field_key
          ).pick(:value)
        CurrentContext.role_map[user_id] = UserLocationSerializer.map_role_value(
          val
        )
      rescue StandardError
        nil
      end

      private

      def preload_roles(ids)
        missing_ids = ids.reject { |id| CurrentContext.role_map.key?(id) }
        return if missing_ids.empty?

        values =
          UserCustomField
            .where(
              user_id: missing_ids,
              name: CurrentContext.resolved_role_field_key
            )
            .pluck(:user_id, :value)
            .to_h
        missing_ids.each do |uid|
          CurrentContext.role_map[uid] = UserLocationSerializer.map_role_value(
            values[uid]
          )
        end
      rescue StandardError
        nil
      end

      def preload_community_levels(ids)
        unless defined?(::DiscourseCommunityLevels::GamificationScoreProvider) &&
                 defined?(::DiscourseCommunityLevels::SerializerHelpers) &&
                 DiscourseCommunityLevels::SerializerHelpers.enabled?
          return
        end

        missing_ids = ids.reject { |id| CurrentContext.level_map.key?(id) }
        return if missing_ids.empty?

        scores =
          ::DiscourseCommunityLevels::GamificationScoreProvider.scores_for(
            missing_ids
          )
        missing_ids.each do |uid|
          CurrentContext.level_map[uid] =
            ::DiscourseCommunityLevels::SerializerHelpers.public_level_payload(
              scores[uid].to_i
            )
        end
      rescue StandardError
        nil
      end
    end
  end
end
