# frozen_string_literal: true

module WhereIsMyFriends
  # Audits where community content actually lives so the public-only
  # `content_supply` baseline can be interpreted correctly.
  #
  # Scopes:
  # - public: uncategorized topics or categories readable by anonymous visitors
  # - members: read-restricted categories that grant access to `everyone`,
  #   `logged_in_users` (newer cores) or an automatic trust-level group, i.e.
  #   what an ordinary signed-in member can read
  # - group_private: every other read-restricted category (staff, private groups)
  #
  # Personal dynamics are excluded from every scope (DynamicMetrics covers them),
  # as are private messages, unlisted topics, deleted records and bot authors.
  class ContentCoverage
    SCOPES = %w[public members group_private].freeze
    COMMUNITY_SCOPES = %w[public members].freeze
    MEMBER_GROUP_KEYS = %i[
      everyone
      logged_in_users
      trust_level_0
      trust_level_1
      trust_level_2
      trust_level_3
      trust_level_4
    ].freeze

    def self.dynamics_category_id
      id = SiteSetting.where_is_my_friends_dynamics_category_id.to_i
      id.positive? ? id : nil
    end

    def self.exclude_dynamics(relation)
      category_id = dynamics_category_id
      return relation if category_id.nil?

      relation.where(
        "topics.category_id IS NULL OR topics.category_id <> ?",
        category_id
      )
    end

    def initialize(since:, as_of: Time.current)
      @since = since
      @as_of = as_of
    end

    def call
      scopes = SCOPES.index_with { |_scope| empty_scope }
      merge_topic_rows(scopes)
      merge_post_rows(scopes)
      merge_unique_repliers(scopes)

      community_topics = sum_scopes(scopes, :topics_created)
      community_replies = sum_scopes(scopes, :replies)

      {
        dynamics_category_excluded: self.class.dynamics_category_id.present?,
        scopes: scopes,
        community: {
          topics_created: community_topics,
          replies: community_replies,
          unique_repliers: community_unique_repliers,
          author_follow_up_posts: sum_scopes(scopes, :author_follow_up_posts),
          replies_on_older_topics: sum_scopes(scopes, :replies_on_older_topics)
        },
        public_share: {
          topics: rate(scopes.dig("public", :topics_created), community_topics),
          replies: rate(scopes.dig("public", :replies), community_replies)
        }
      }
    end

    private

    def empty_scope
      {
        topics_created: 0,
        unique_topic_authors: 0,
        replies: 0,
        unique_repliers: 0,
        replies_on_older_topics: 0,
        author_follow_up_posts: 0
      }
    end

    def merge_topic_rows(scopes)
      window_topics
        .group(Arel.sql(scope_sql))
        .pluck(
          Arel.sql(scope_sql),
          Arel.sql("COUNT(*)"),
          Arel.sql("COUNT(DISTINCT topics.user_id)")
        )
        .each do |scope, topics, authors|
          scopes[scope][:topics_created] = topics
          scopes[scope][:unique_topic_authors] = authors
        end
    end

    def merge_post_rows(scopes)
      author_sql = "posts.user_id = topics.user_id"
      older_sql = sanitize("topics.created_at < ?", @since)

      window_posts
        .group(Arel.sql(scope_sql), Arel.sql(author_sql), Arel.sql(older_sql))
        .pluck(
          Arel.sql(scope_sql),
          Arel.sql(author_sql),
          Arel.sql(older_sql),
          Arel.sql("COUNT(*)")
        )
        .each do |scope, author_post, older_topic, count|
          if author_post
            scopes[scope][:author_follow_up_posts] += count
          else
            scopes[scope][:replies] += count
            scopes[scope][:replies_on_older_topics] += count if older_topic
          end
        end
    end

    def merge_unique_repliers(scopes)
      window_replies
        .group(Arel.sql(scope_sql))
        .pluck(Arel.sql(scope_sql), Arel.sql("COUNT(DISTINCT posts.user_id)"))
        .each { |scope, repliers| scopes[scope][:unique_repliers] = repliers }
    end

    def community_unique_repliers
      window_replies
        .where(Arel.sql("#{scope_sql} IN ('public', 'members')"))
        .distinct
        .count("posts.user_id")
    end

    def window_topics
      self
        .class
        .exclude_dynamics(
          Topic.joins(
            "LEFT OUTER JOIN categories ON categories.id = topics.category_id"
          )
        )
        .where(archetype: Archetype.default, visible: true, deleted_at: nil)
        .where(created_at: @since..@as_of)
        .where("topics.user_id > 0")
    end

    def window_posts
      self
        .class
        .exclude_dynamics(
          Post.joins(:topic).joins(
            "LEFT OUTER JOIN categories ON categories.id = topics.category_id"
          )
        )
        .where(
          topics: {
            archetype: Archetype.default,
            visible: true,
            deleted_at: nil
          }
        )
        .where(
          posts: {
            post_type: Post.types[:regular],
            hidden: false,
            deleted_at: nil,
            created_at: @since..@as_of
          }
        )
        .where("posts.post_number > 1 AND posts.user_id > 0")
    end

    def window_replies
      window_posts.where("posts.user_id <> topics.user_id")
    end

    def scope_sql
      @scope_sql ||= <<~SQL.squish
        CASE
          WHEN categories.id IS NULL OR categories.read_restricted = FALSE
            THEN 'public'
          WHEN EXISTS (
            SELECT 1 FROM category_groups member_access
            WHERE member_access.category_id = categories.id
              AND member_access.group_id IN (#{member_group_ids.join(",")})
          ) THEN 'members'
          ELSE 'group_private'
        END
      SQL
    end

    def member_group_ids
      Group::AUTO_GROUPS.values_at(*MEMBER_GROUP_KEYS).compact.map(&:to_i)
    end

    def sum_scopes(scopes, key)
      COMMUNITY_SCOPES.sum { |scope| scopes.dig(scope, key).to_i }
    end

    def sanitize(sql, *values)
      ActiveRecord::Base.sanitize_sql_array([sql, *values])
    end

    def rate(numerator, denominator)
      return 0.0 if denominator.to_i.zero?

      (numerator.to_f / denominator).round(4)
    end
  end
end
