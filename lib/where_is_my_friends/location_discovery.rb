# frozen_string_literal: true

require_relative "location_discovery/filters"
require_relative "location_discovery/radius_expander"
require_relative "location_discovery/city_grouper"
require_relative "location_discovery/serializer"

module WhereIsMyFriends
  # Lightweight orchestrator for nearby member discovery.
  #
  # Delegates to four focused sub-components:
  #   LocationDiscovery::Filters        — attribute & mutual-intent filtering
  #   LocationDiscovery::RadiusExpander — radius expansion & mutual-intent fallback
  #   LocationDiscovery::CityGrouper    — city key lookup & network grouping
  #   LocationDiscovery::Serializer     — batch-enriched UserLocationSerializer payloads
  class LocationDiscovery
    IDENTITY_PAIR_MAP = Filters::IDENTITY_PAIR_MAP

    def initialize(user:, guardian:, origin:, raw_filters:, filterable_fields:, mutual_only: false)
      @user = user
      @guardian = guardian
      @member_selection = ViewerAwareMemberSelection.new(viewer: user, guardian: guardian)
      @origin = origin
      @mutual_only = ActiveModel::Type::Boolean.new.cast(mutual_only)
      @filters =
        Filters.new(viewer: user, raw_filters: raw_filters, filterable_fields: filterable_fields)
      @city_grouper = CityGrouper.new(origin: origin)
      @serializer =
        Serializer.new(user: user, guardian: guardian, origin: origin, filters_helper: @filters)
      @radius_expander = RadiusExpander.new
    end

    def call
      return { state: "setup", users: [] } if @origin.blank?

      radius = @origin.effective_discovery_radius_km
      validated = @filters.validated_filters
      outcome =
        @radius_expander.call(
          radius: radius,
          mutual_only: @mutual_only,
        ) do |effective_radius, mutual_only|
          discover_nearby(effective_radius, validated, mutual_only: mutual_only)
        end

      return limited_result(radius) if outcome.users.empty? && outcome.results_limited
      return empty_result(radius) if outcome.users.empty?

      effective_radius = outcome.expanded ? outcome.expanded_radius_km : radius
      result = { state: "ready", users: outcome.users, city_groups: outcome.city_groups }.merge(
        local_topic_snapshot(effective_radius),
      )
      result[:results_limited] = true if outcome.results_limited
      if outcome.expanded
        result[:expanded_radius] = true
        result[:original_radius_km] = outcome.original_radius_km
        result[:expanded_radius_km] = outcome.expanded_radius_km
      end
      result[:mutual_intent_fallback] = true if outcome.mutual_intent_fallback
      result
    end

    private

    def discover_nearby(radius, filters, mutual_only:)
      nearby_keys = @city_grouper.city_keys_within(radius)

      locations =
        UserLocation
          .discoverable
          .where(city_key: nearby_keys)
          .where.not(user_id: @user.id)
          .includes(user: %i[user_option user_profile user_stat])
          .joins(:user)

      viewer_raw_cf = @filters.viewer_raw_custom_fields
      locations = @filters.apply_attribute_filters(locations, filters)

      if mutual_only
        locations = @filters.apply_mutual_intent_scope(locations, viewer_raw_cf)
        return [], [], false if locations.nil?
      end

      limit = UserLocation.discovery_limit(SiteSetting.where_is_my_friends_max_users_display)
      conn = ActiveRecord::Base.connection
      order_sql =
        "CASE " \
          "WHEN users.last_seen_at >= #{conn.quote(7.days.ago)} THEN 0 " \
          "WHEN users.last_seen_at >= #{conn.quote(30.days.ago)} THEN 1 " \
          "WHEN users.last_seen_at >= #{conn.quote(90.days.ago)} THEN 2 " \
          "ELSE 3 END, users.last_seen_at DESC NULLS LAST, users.id ASC"
      selection =
        @member_selection.select(
          scope: locations.order(Arel.sql(order_sql)),
          limit: limit,
          scan_limit: limit * ViewerAwareMemberSelection::DEFAULT_SCAN_MULTIPLIER,
          &:user
        )
      locations = selection.items
      results_limited = selection.limited

      user_ids = locations.map(&:user_id)
      cf_raw_map = @filters.load_custom_field_raw_values(user_ids)
      cf_raw_map[@user.id] = viewer_raw_cf
      cf_map = @filters.format_custom_field_values(cf_raw_map, user_ids)

      if mutual_only
        locations = @filters.select_mutual_intent_locations(locations, viewer_raw_cf, cf_raw_map)
      end

      users =
        @serializer.serialize_all(
          locations: locations,
          cf_raw_map: cf_raw_map,
          cf_map: cf_map,
          viewer_raw_cf: viewer_raw_cf,
        )
      groups = @city_grouper.group(locations: locations, serialized_users: users)

      [users, groups, results_limited]
    end

    def empty_result(radius)
      nearby_keys = @city_grouper.nearby_city_keys_excluding_origin(radius)
      nearby_city_count =
        UserLocation.discoverable.where(city_key: nearby_keys).where.not(user_id: @user.id).count
      protected_count =
        if nearby_city_count.zero?
          { nearby_city_count: 0, nearby_city_count_suppressed: false }
        else
          AggregatePrivacy.protect_counts(
            { nearby_city_count: nearby_city_count },
            :nearby_city_count,
          )
        end

      { state: "empty", users: [] }.merge(protected_count).merge(local_topic_snapshot(radius))
    end

    def limited_result(radius)
      { state: "limited", users: [], results_limited: true }.merge(local_topic_snapshot(radius))
    end

    def local_topic_snapshot(radius)
      city_keys = @city_grouper.city_keys_within(radius)
      {
        local_topics: LocalTopics.new(user: @user, city_keys: city_keys).call,
        local_topic_compose_url: LocalTopics.compose_url(@origin.city_key),
        local_topic_search_url: LocalTopics.search_url(@origin.city_key),
      }
    end
  end
end
