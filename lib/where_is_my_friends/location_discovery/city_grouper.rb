# frozen_string_literal: true

module WhereIsMyFriends
  class LocationDiscovery
    class CityGrouper
      def initialize(origin:, city_network: CityNetwork.new, lookup: CityCentroidLookup.instance)
        @origin = origin
        @city_network = city_network
        @lookup = lookup
      end

      def city_keys_within(radius)
        @lookup.city_keys_within_radius(@origin.city_key, radius)
      end

      def nearby_city_keys_excluding_origin(radius)
        city_keys_within(radius) - [@origin.city_key]
      end

      def group(locations:, serialized_users:)
        @city_network.group_members(
          origin_city_key: @origin.city_key,
          locations: locations,
          serialized_users: serialized_users,
        )
      end
    end
  end
end
