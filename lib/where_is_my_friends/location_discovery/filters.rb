# frozen_string_literal: true

module WhereIsMyFriends
  class LocationDiscovery
    class Filters
      IDENTITY_PAIR_MAP = {
        "男主" => ["男", %w[主动 双]],
        "男被" => ["男", %w[被动 双]],
        "女主" => ["女", %w[主动 双]],
        "女被" => ["女", %w[被动 双]],
      }.freeze

      def initialize(viewer:, raw_filters:, filterable_fields:)
        @viewer = viewer
        @raw_filters = raw_filters
        @filterable_fields = filterable_fields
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

      def viewer_raw_custom_fields
        @viewer_raw_custom_fields ||= load_custom_field_raw_values([@viewer.id])[@viewer.id] || {}
      end

      def apply_attribute_filters(locations, filters)
        filters.reduce(locations) do |scope, (key, values)|
          scope.where(
            "EXISTS (SELECT 1 FROM user_custom_fields ucf_filter " \
              "WHERE ucf_filter.user_id = user_locations.user_id " \
              "AND ucf_filter.name = ? AND ucf_filter.value IN (?))",
            key,
            values,
          )
        end
      end

      def apply_mutual_intent_scope(locations, viewer_raw_cf)
        gender_field = @filterable_fields.find { |f| f[:name] == "性别" }
        role_field = @filterable_fields.find { |f| f[:name] == "属性" }
        want_field = @filterable_fields.find { |f| f[:name] == "想认识" }
        return nil unless gender_field && role_field && want_field

        viewer_wants = Array(viewer_raw_cf["想认识"])
        viewer_ids =
          identities_for(
            gender: Array(viewer_raw_cf["性别"]).first,
            role: Array(viewer_raw_cf["属性"]).first,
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
            viewer_ids,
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
          pair_binds.push(gender_field[:key], gender, role_field[:key], roles.uniq)
        end

        locations.where(pair_clauses.join(" OR "), *pair_binds)
      end

      def select_mutual_intent_locations(locations, viewer_raw_cf, cf_raw_map)
        locations.select do |location|
          mutual_intent_match?(viewer_raw_cf, cf_raw_map[location.user_id] || {})
        end
      end

      def load_custom_field_raw_values(user_ids)
        return {} if @filterable_fields.empty? || user_ids.empty?

        keys = @filterable_fields.map { |field| field[:key] }
        name_map =
          @filterable_fields.each_with_object({}) do |field, values|
            values[field[:key]] = field[:name]
          end

        UserCustomField
          .where(user_id: user_ids.uniq, name: keys)
          .pluck(:user_id, :name, :value)
          .group_by(&:first)
          .transform_values do |rows|
            rows.each_with_object(Hash.new { |h, k| h[k] = [] }) do |(_uid, key, value), values|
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
          identities_for(gender: Array(viewer_cf["性别"]).first, role: Array(viewer_cf["属性"]).first)
        candidate_ids =
          identities_for(
            gender: Array(candidate_cf["性别"]).first,
            role: Array(candidate_cf["属性"]).first,
          )
        return false if viewer_ids.empty? || candidate_ids.empty?

        (viewer_wants & candidate_ids).any? && (candidate_wants & viewer_ids).any?
      end

      private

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
    end
  end
end
