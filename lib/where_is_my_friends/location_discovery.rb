# frozen_string_literal: true

module WhereIsMyFriends
  class LocationDiscovery
    IDENTITY_PAIR_MAP = {
      "男主" => ["男", %w[主动 双]],
      "男被" => ["男", %w[被动 双]],
      "女主" => ["女", %w[主动 双]],
      "女被" => ["女", %w[被动 双]]
    }.freeze

    def initialize(
      user:,
      guardian:,
      origin:,
      raw_filters:,
      filterable_fields:,
      mutual_only: false
    )
      @user = user
      @guardian = guardian
      @member_selection =
        ViewerAwareMemberSelection.new(viewer: user, guardian: guardian)
      @origin = origin
      @raw_filters = raw_filters
      @filterable_fields = filterable_fields
      @mutual_only = ActiveModel::Type::Boolean.new.cast(mutual_only)
    end

    def call
      return { state: "setup", users: [] } if @origin.blank?

      radius = @origin.effective_discovery_radius_km
      filters = validated_filters
      users, city_groups, results_limited = discover_nearby(radius, filters)
      expanded = false

      if users.empty? && radius < 200
        users, city_groups, expanded_results_limited =
          discover_nearby(200, filters)
        results_limited ||= expanded_results_limited
        expanded = true if users.any?
      end

      return limited_result(radius) if users.empty? && results_limited
      return empty_result(radius) if users.empty?

      result = { state: "ready", users: users, city_groups: city_groups }.merge(
        local_topic_snapshot(radius)
      )
      result[:results_limited] = true if results_limited
      if expanded
        result[:expanded_radius] = true
        result[:original_radius_km] = radius
        result[:expanded_radius_km] = 200
      end
      result
    end

    private

    def discover_nearby(radius, filters)
      nearby_keys =
        CityCentroidLookup.instance.city_keys_within_radius(
          @origin.city_key,
          radius
        )

      locations =
        UserLocation
          .discoverable
          .where(city_key: nearby_keys)
          .where.not(user_id: @user.id)
          .includes(user: %i[user_option user_profile user_stat])
          .joins(:user)

      fields = @filterable_fields
      viewer_raw_cf =
        load_custom_field_raw_values([@user.id], fields)[@user.id] || {}

      filters.each do |key, values|
        locations =
          locations.where(
            "EXISTS (SELECT 1 FROM user_custom_fields ucf_filter " \
              "WHERE ucf_filter.user_id = user_locations.user_id " \
              "AND ucf_filter.name = ? AND ucf_filter.value IN (?))",
            key,
            values
          )
      end

      if @mutual_only
        locations = apply_mutual_intent_scope(locations, viewer_raw_cf, fields)
        return [], [], false if locations.nil?
      end

      limit =
        UserLocation.discovery_limit(
          SiteSetting.where_is_my_friends_max_users_display
        )
      selection =
        @member_selection.select(
          scope:
            locations.order(
              Arel.sql(
                "CASE WHEN users.last_seen_at >= #{ActiveRecord::Base.connection.quote(90.days.ago)} THEN 0 ELSE 1 END, users.last_seen_at DESC NULLS LAST, users.id ASC"
              )
            ),
          limit: limit,
          scan_limit:
            limit * ViewerAwareMemberSelection::DEFAULT_SCAN_MULTIPLIER,
          &:user
        )
      locations = selection.items
      results_limited = selection.limited

      user_ids = locations.map(&:user_id)
      cf_raw_map = load_custom_field_raw_values(user_ids, fields)
      cf_raw_map[@user.id] = viewer_raw_cf
      cf_map = format_custom_field_values(cf_raw_map, user_ids)

      if @mutual_only
        locations =
          locations.select do |location|
            mutual_intent_match?(
              viewer_raw_cf,
              cf_raw_map[location.user_id] || {}
            )
          end
        user_ids = locations.map(&:user_id)
      end

      level_map = load_community_levels(user_ids)
      role_map = load_interaction_roles(user_ids, cf_map)
      public_interests_map = load_public_interests(user_ids)
      invitation_map = load_invitation_availability(locations.map(&:user))
      latest_dynamics_map = load_latest_dynamics(user_ids)
      user_tags_map = load_user_tags(locations.map(&:user))

      users =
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
                mutual_intent_match?(viewer_raw_cf, cf_raw_map[uid] || {}),
              community_level: level_map[uid],
              role_key: role_map[uid],
              public_interests: public_interests_map[uid] || [],
              invitation_interests: invite_info[:common_interests] || [],
              can_invite: !!invite_info[:can_invite],
              channel_mode: invite_info[:channel_mode],
              latest_dynamic: latest_dynamics_map[uid],
              user_tags: user_tags_map[uid] || []
            },
            root: false,
            scope: @guardian
          )
        end

      groups =
        CityNetwork.new.group_members(
          origin_city_key: @origin.city_key,
          locations: locations,
          serialized_users: users
        )

      [users, groups, results_limited]
    end

    def empty_result(radius)
      nearby_keys =
        CityCentroidLookup.instance.city_keys_within_radius(
          @origin.city_key,
          radius
        ) - [@origin.city_key]
      nearby_city_count =
        UserLocation
          .discoverable
          .where(city_key: nearby_keys)
          .where.not(user_id: @user.id)
          .count
      protected_count =
        if nearby_city_count.zero?
          { nearby_city_count: 0, nearby_city_count_suppressed: false }
        else
          AggregatePrivacy.protect_counts(
            { nearby_city_count: nearby_city_count },
            :nearby_city_count
          )
        end

      { state: "empty", users: [] }.merge(protected_count).merge(
        local_topic_snapshot(radius)
      )
    end

    def limited_result(radius)
      { state: "limited", users: [], results_limited: true }.merge(
        local_topic_snapshot(radius)
      )
    end

    def local_topic_snapshot(radius)
      city_keys =
        CityCentroidLookup.instance.city_keys_within_radius(
          @origin.city_key,
          radius
        )
      {
        local_topics: LocalTopics.new(user: @user, city_keys: city_keys).call,
        local_topic_compose_url: LocalTopics.compose_url(@origin.city_key)
      }
    end

    def validated_filters
      raw = @raw_filters
      return {} if raw.blank? || !raw.respond_to?(:to_unsafe_h)

      allowed =
        @filterable_fields.each_with_object({}) do |field, values|
          values[field[:key]] = field[:options].to_set
        end

      raw
        .to_unsafe_h
        .each_with_object({}) do |(key, value), result|
          allowed_options = allowed[key]
          next unless allowed_options

          values =
            Array(value)
              .map { |entry| entry.to_s.strip }
              .reject(&:blank?)
              .select { |entry| allowed_options.include?(entry) }
              .uniq
          result[key] = values if values.any?
        end
    end

    def apply_mutual_intent_scope(locations, viewer_raw_cf, fields)
      gender_field = fields.find { |f| f[:name] == "性别" }
      role_field = fields.find { |f| f[:name] == "属性" }
      want_field = fields.find { |f| f[:name] == "想认识" }
      return nil unless gender_field && role_field && want_field

      viewer_wants = Array(viewer_raw_cf["想认识"])
      viewer_ids =
        identities_for(
          gender: Array(viewer_raw_cf["性别"]).first,
          role: Array(viewer_raw_cf["属性"]).first
        )
      return nil if viewer_wants.empty? || viewer_ids.empty?

      gender_roles = Hash.new { |h, k| h[k] = [] }
      viewer_wants.each do |wanted|
        pair = IDENTITY_PAIR_MAP[wanted]
        next unless pair

        gender_roles[pair[0]].concat(pair[1])
      end
      return nil if gender_roles.empty?

      locations =
        locations.where(
          "EXISTS (SELECT 1 FROM user_custom_fields ucf_want " \
            "WHERE ucf_want.user_id = user_locations.user_id " \
            "AND ucf_want.name = ? AND ucf_want.value IN (?))",
          want_field[:key],
          viewer_ids
        )

      pair_clauses = []
      pair_binds = []
      gender_roles.each do |gender, roles|
        pair_clauses << (
          "(EXISTS (SELECT 1 FROM user_custom_fields ucf_g " \
            "WHERE ucf_g.user_id = user_locations.user_id " \
            "AND ucf_g.name = ? AND ucf_g.value = ?) " \
            "AND EXISTS (SELECT 1 FROM user_custom_fields ucf_r " \
            "WHERE ucf_r.user_id = user_locations.user_id " \
            "AND ucf_r.name = ? AND ucf_r.value IN (?)))"
        )
        pair_binds.push(
          gender_field[:key],
          gender,
          role_field[:key],
          roles.uniq
        )
      end

      locations.where(pair_clauses.join(" OR "), *pair_binds)
    end

    def load_custom_field_raw_values(user_ids, fields)
      return {} if fields.empty? || user_ids.empty?

      keys = fields.map { |field| field[:key] }
      name_map =
        fields.each_with_object({}) do |field, values|
          values[field[:key]] = field[:name]
        end

      UserCustomField
        .where(user_id: user_ids.uniq, name: keys)
        .pluck(:user_id, :name, :value)
        .group_by(&:first)
        .transform_values do |rows|
          rows.each_with_object(
            Hash.new { |h, k| h[k] = [] }
          ) do |(_uid, key, value), values|
            values[name_map[key]] << value if value.present?
          end
        end
    end

    def format_custom_field_values(raw_map, user_ids)
      user_ids.each_with_object({}) do |uid, result|
        entry = raw_map[uid]
        result[uid] = if entry
          entry.transform_values { |vals| vals.uniq.join("、") }
        else
          {}
        end
      end
    end

    def mutual_intent_match?(viewer_cf, candidate_cf)
      viewer_wants = Array(viewer_cf["想认识"])
      candidate_wants = Array(candidate_cf["想认识"])
      return false if viewer_wants.empty? || candidate_wants.empty?

      viewer_ids =
        identities_for(
          gender: Array(viewer_cf["性别"]).first,
          role: Array(viewer_cf["属性"]).first
        )
      candidate_ids =
        identities_for(
          gender: Array(candidate_cf["性别"]).first,
          role: Array(candidate_cf["属性"]).first
        )
      return false if viewer_ids.empty? || candidate_ids.empty?

      (viewer_wants & candidate_ids).any? && (candidate_wants & viewer_ids).any?
    end

    def identities_for(gender:, role:)
      return [] if %w[男 女].exclude?(gender)

      case role
      when "主动"
        ["#{gender}主"]
      when "被动"
        ["#{gender}被"]
      when "双"
        ["#{gender}主", "#{gender}被"]
      else
        []
      end
    end

    def load_public_interests(user_ids)
      return {} if user_ids.empty?
      unless SiteSetting.where_is_my_friends_interest_onboarding_enabled
        return {}
      end

      profiles =
        WhereIsMyFriendsInterestProfile
          .where(
            user_id: user_ids,
            personalization_enabled: true,
            show_interests_publicly: true
          )
          .where.not(completed_at: nil)
          .includes(:interests)
          .to_a
      return {} if profiles.empty?

      tag_ids = profiles.flat_map { |p| p.interests.map(&:tag_id) }.uniq
      return {} if tag_ids.empty?

      visible_tags =
        DiscourseTagging
          .visible_tags(@guardian)
          .where(id: tag_ids)
          .index_by(&:id)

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
      unless SiteSetting.where_is_my_friends_practice_invitations_enabled
        return {}
      end

      PracticeInvitationEligibility.bulk_availability(
        sender: @user,
        recipients: users
      )
    rescue StandardError
      {}
    end

    def load_latest_dynamics(user_ids)
      return {} if user_ids.empty?
      return {} unless SiteSetting.where_is_my_friends_dynamics_enabled
      unless SiteSetting.where_is_my_friends_dynamics_member_preview_enabled
        return {}
      end

      DynamicFeed.new(viewer: @user, guardian: @guardian).latest_by_user_ids(
        user_ids
      )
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

      scores =
        DiscourseCommunityLevels::GamificationScoreProvider.scores_for(user_ids)
      user_ids.each_with_object({}) do |uid, map|
        map[
          uid
        ] = DiscourseCommunityLevels::SerializerHelpers.public_level_payload(
          scores[uid].to_i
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
          val =
            cfs.values.find do |v|
              UserLocationSerializer.map_role_value(v).present?
            end
          role_map[uid] = UserLocationSerializer.map_role_value(
            val
          ) if val.present?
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
