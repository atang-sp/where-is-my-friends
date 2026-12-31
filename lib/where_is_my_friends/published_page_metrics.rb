# frozen_string_literal: true

module WhereIsMyFriends
  module PublishedPageCtaTracker
    private

    def track_where_is_my_friends_published_page_cta
      return if !request.get? || request.xhr?

      target = params[:from_pub].to_s
      return if PublishedPageMetrics::CTA_TARGETS.exclude?(target)

      PublishedPageMetrics.record_cta_click!(target)
    end
  end

  # Privacy-safe aggregate observability for public `/pub/<slug>` pages.
  # Combines Discourse core `topic_views` (where anonymous rows on a
  # `login_required` forum come from `/pub/`) with daily aggregate CTA click
  # counters in `plugin_store_rows`. Stores zero user IDs, IPs, or topic IDs.
  class PublishedPageMetrics
    PLUGIN_NAME = "where-is-my-friends"
    KEY_PREFIX = "published_page_cta"
    CTA_TARGETS = %w[unlock discussion].freeze

    def self.key_for(target, date)
      "#{KEY_PREFIX}:#{target}:#{date.iso8601}"
    end

    def self.record_cta_click!(target, at: Time.current)
      target_key = target.to_s
      return if CTA_TARGETS.exclude?(target_key)
      return unless SiteSetting.where_is_my_friends_enabled

      date = at.in_time_zone.to_date
      DB.exec(
        <<~SQL,
          INSERT INTO plugin_store_rows (plugin_name, key, type_name, value)
          VALUES (:plugin_name, :key, 'integer', '1')
          ON CONFLICT (plugin_name, key)
          DO UPDATE SET value = (
            COALESCE(NULLIF(plugin_store_rows.value, ''), '0')::integer + 1
          )::text
        SQL
        plugin_name: PLUGIN_NAME,
        key: key_for(target_key, date)
      )
    rescue StandardError => e
      Rails.logger.warn(
        "Failed to record published-page CTA metric: #{e.class}"
      )
    end

    def initialize(since:, as_of: Time.current)
      @since = since
      @as_of = as_of
    end

    def call
      public_topic_ids = PublishedPage.where(public: true).pluck(:topic_id)
      views_scope =
        if public_topic_ids.empty?
          TopicViewItem.none
        else
          TopicViewItem.where(
            topic_id: public_topic_ids,
            viewed_at: date_range
          )
        end

      unlock_clicks = sum_cta_clicks("unlock")
      discussion_clicks = sum_cta_clicks("discussion")

      {
        public_pages_total: public_topic_ids.length,
        anonymous_views: views_scope.where(user_id: nil).count,
        member_views: views_scope.where.not(user_id: nil).count,
        unlock_cta_clicks: unlock_clicks,
        discussion_cta_clicks: discussion_clicks,
        total_cta_clicks: unlock_clicks + discussion_clicks
      }
    end

    private

    def date_range
      @since.in_time_zone.to_date..@as_of.in_time_zone.to_date
    end

    def sum_cta_clicks(target)
      keys = date_range.map { |date| self.class.key_for(target, date) }
      return 0 if keys.empty?

      PluginStoreRow
        .where(plugin_name: PLUGIN_NAME, key: keys)
        .pluck(:value)
        .sum { |val| val.to_i }
    end
  end
end
