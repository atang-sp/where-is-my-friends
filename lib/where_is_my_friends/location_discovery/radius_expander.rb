# frozen_string_literal: true

module WhereIsMyFriends
  class LocationDiscovery
    class RadiusExpander
      EXPANDED_RADIUS_KM = 200

      Result =
        Data.define(
          :users,
          :city_groups,
          :results_limited,
          :expanded,
          :original_radius_km,
          :expanded_radius_km,
          :mutual_intent_fallback,
        )

      def call(radius:, mutual_only:, &discover)
        outcome = expand_for_radius(radius, mutual_only: mutual_only, &discover)
        mutual_intent_fallback = false

        if mutual_only && outcome[:users].empty?
          fallback_outcome = expand_for_radius(radius, mutual_only: false, &discover)
          if fallback_outcome[:users].any?
            outcome = fallback_outcome
            mutual_intent_fallback = true
          else
            outcome[:results_limited] ||= fallback_outcome[:results_limited]
          end
        end

        Result.new(
          users: outcome[:users],
          city_groups: outcome[:city_groups],
          results_limited: outcome[:results_limited],
          expanded: outcome[:expanded],
          original_radius_km: (radius if outcome[:expanded]),
          expanded_radius_km: (EXPANDED_RADIUS_KM if outcome[:expanded]),
          mutual_intent_fallback: mutual_intent_fallback,
        )
      end

      private

      def expand_for_radius(radius, mutual_only:, &discover)
        users, city_groups, results_limited = discover.call(radius, mutual_only)
        expanded = false

        if users.empty? && radius < EXPANDED_RADIUS_KM
          users, city_groups, expanded_results_limited =
            discover.call(EXPANDED_RADIUS_KM, mutual_only)
          results_limited ||= expanded_results_limited
          expanded = true if users.any?
        end

        {
          users: users,
          city_groups: city_groups,
          results_limited: results_limited,
          expanded: expanded,
        }
      end
    end
  end
end
