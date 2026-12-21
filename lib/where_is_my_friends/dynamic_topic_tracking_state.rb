# frozen_string_literal: true

module WhereIsMyFriends
  # Keeps Discourse's topic tracking state aligned with the plugin's
  # TopicQuery filter that hides personal dynamics from ordinary topic lists.
  # Without this, unread replies in dynamics are counted in /new and /unread
  # even though those topics are filtered out of the corresponding lists.
  module DynamicTopicTrackingState
    ORDER_BY_SQL = " ORDER BY topics.bumped_at DESC"

    def report_raw_sql(*args, **kwargs)
      sql = super
      condition = <<~SQL.squish
        AND NOT EXISTS (
          SELECT 1
          FROM topic_custom_fields
          WHERE topic_custom_fields.topic_id = topics.id
            AND topic_custom_fields.name = #{Topic.connection.quote(WhereIsMyFriends::DynamicFeed::FIELD)}
        )
      SQL

      if sql.end_with?(ORDER_BY_SQL)
        "#{sql.delete_suffix(ORDER_BY_SQL)}\n#{condition}\n#{ORDER_BY_SQL}"
      else
        "#{sql}\n#{condition}"
      end
    end

    def publish_new(topic)
      return if WhereIsMyFriends::DynamicFeed.dynamic?(topic)

      super
    end

    def publish_latest(topic)
      return if WhereIsMyFriends::DynamicFeed.dynamic?(topic)

      super
    end

    def publish_unread(post)
      return if WhereIsMyFriends::DynamicFeed.dynamic?(post.topic)

      super
    end
  end
end
