# frozen_string_literal: true

module WhereIsMyFriends
  class LocationOverview
    CALLOUT_DISMISS_COOLDOWN = 7.days

    PROJECTIONS = {
      page: :page_projection,
      callout: :callout_projection,
      presence: :presence_projection,
    }.freeze

    def initialize(user:)
      @user = user
    end

    def call(projection: :page)
      send(PROJECTIONS.fetch(projection))
    end

    private

    def page_projection
      location = current_location
      {
        state: state_for(location),
        current_user: {
          id: @user.id,
          username: @user.username,
        },
        location: location_metadata(location),
        active_participants: active_participants,
        city_suggestions: city_suggestions,
        city_directory: CityNetwork.new.directory,
        city_catalogue: CityCentroidLookup.instance.catalogue,
        settings: client_settings,
        profile_location: profile_location,
        filterable_fields:
          resolved_filterable_fields.map do |field|
            field.slice(:name, :key, :field_type, :options)
          end,
      }
    end

    def callout_projection
      location = current_location
      protected_new_nearby_count =
        AggregatePrivacy.protect_counts(
          { new_nearby_count: new_nearby_count(location) },
          :new_nearby_count,
        )
      city_directory, total_count, city_count = CityNetwork.new.directory_with_totals
      protected_total = AggregatePrivacy.protect_counts({ count: total_count }, :count)
      participants =
        if protected_total[:count_suppressed]
          { suppressed: true }
        else
          { suppressed: false, count: protected_total[:count], city_count: city_count }
        end

      {
        state: state_for(location),
        dismissed: callout_dismissed?(location),
        location: location_metadata(location),
        active_participants: participants,
        city_directory: city_directory,
        profile_location:
          location.present? ? @user.user_profile&.location.presence : profile_location,
      }.merge(protected_new_nearby_count)
    end

    def presence_projection
      { has_location: current_location.present?, profile_location: profile_location }
    end

    def current_location
      return @current_location if defined?(@current_location)

      @current_location = UserLocation.active_for_discovery.find_by(user_id: @user.id)
    end

    IGNORED_CITY_PLACEHOLDERS = %w[地球 earth all 国内 中国 china 无 none 随时变动中 海外].freeze

    def profile_location
      return @profile_location if defined?(@profile_location)

      raw = @user.user_profile&.location.presence || region_field_suggestion
      @profile_location = raw
    end

    def region_field_suggestion
      field = UserField.find_by(name: "地区", field_type: %w[text dropdown])
      return nil unless field

      val =
        UserCustomField
          .where(user_id: @user.id, name: "user_field_#{field.id}")
          .pick(:value)
          .to_s
          .strip
      return nil if val.blank? || val.length > 20
      return nil if val.match?(%r{[/,，、&|]}) || val.match?(/\p{Han}\s+\p{Han}/)
      return nil if IGNORED_CITY_PLACEHOLDERS.include?(val.downcase)

      val
    end

    def state_for(location)
      location.present? ? "ready" : "setup"
    end

    def location_metadata(location)
      return nil if location.blank?

      {
        city: location.city,
        region: location.region,
        discovery_mode: location.discovery_mode,
        discovery_radius_km: location.effective_discovery_radius_km,
      }
    end

    def city_suggestions
      active =
        UserLocation
          .discoverable
          .select("city_key, MIN(city) AS city, COUNT(*) AS member_count")
          .group(:city_key)
          .order("COUNT(*) DESC, MIN(city)")
          .limit(20)
          .map do |location|
            AggregatePrivacy.protect_counts(
              { city: location.city, city_key: location.city_key, count: location.member_count },
              :count,
            )
          end

      seen_keys = active.map { |suggestion| suggestion[:city_key] }.to_set

      seeds =
        SiteSetting
          .where_is_my_friends_seed_cities
          .to_s
          .split("|")
          .map(&:strip)
          .reject(&:blank?)
          .filter_map do |name|
            key = UserLocation.normalize_city(name)
            next if seen_keys.include?(key)

            seen_keys.add(key)
            { city: name, city_key: key, count: 0 }
          end

      (active + seeds).first(30)
    end

    def client_settings
      settings = {
        virtual_location_enabled: SiteSetting.where_is_my_friends_enable_virtual_location,
        map_provider: SiteSetting.where_is_my_friends_map_provider,
        aggregate_privacy_threshold: AggregatePrivacy.threshold,
        default_discovery_radius_km: UserLocation.default_discovery_radius_km,
        discovery_radius_options_km: UserLocation::DISCOVERY_RADIUS_OPTIONS_KM,
      }

      case settings[:map_provider]
      when "amap"
        settings[:amap_api_key] = SiteSetting.where_is_my_friends_amap_api_key.presence
      when "baidu"
        settings[:baidu_api_key] = SiteSetting.where_is_my_friends_baidu_api_key.presence
      end

      settings.compact
    end

    def active_participants
      scope = UserLocation.discoverable
      count = scope.count
      protected = AggregatePrivacy.protect_counts({ count: count }, :count)
      return { suppressed: true } if protected[:count_suppressed]

      { suppressed: false, count: protected[:count], city_count: scope.distinct.count(:city_key) }
    end

    def new_nearby_count(location)
      return 0 if location.blank?

      radius = location.effective_discovery_radius_km
      nearby_keys = CityCentroidLookup.instance.city_keys_within_radius(location.city_key, radius)

      UserLocation
        .discoverable
        .where(city_key: nearby_keys)
        .where.not(user_id: @user.id)
        .where("user_locations.updated_at > ?", 7.days.ago)
        .count
    end

    def resolved_filterable_fields
      @resolved_filterable_fields ||= FilterableFields.resolve
    end

    def callout_dismissed?(location)
      return false if location.blank?

      now = Time.current
      WhereIsMyFriendsEvent.where(
        user_id: @user.id,
        event_name: "local_callout_dismissed",
        created_at: (now - CALLOUT_DISMISS_COOLDOWN)..now,
      ).exists?
    end
  end
end
