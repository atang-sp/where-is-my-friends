# frozen_string_literal: true

module WhereIsMyFriends
  # Forum-wide engagement and retention aggregates built on Discourse core
  # `user_visits` and posts. Only counts and rates are returned.
  #
  # New-user cohorts have the same length as the report window but end
  # `mature_after` days before `as_of`, so every horizon has fully observable
  # members regardless of the selected window:
  # - d7: returned on any day 1–7 after the signup date
  # - d30: returned on any day 8–30 after the signup date
  # - first_contribution_7d: posted a topic or reply (non-PM) within 7 days
  class RetentionMetrics
    RETURN_HORIZONS = {
      d7: {
        mature_after: 7,
        from_day: 1,
        to_day: 7
      },
      d30: {
        mature_after: 30,
        from_day: 8,
        to_day: 30
      }
    }.freeze
    FIRST_CONTRIBUTION_DAYS = 7
    STICKINESS_DAYS = 30

    def initialize(since:, as_of: Time.current)
      @since = since
      @as_of = as_of
      @window_length = as_of - since
    end

    def call
      {
        active_users: active_users,
        contributors: contributors,
        new_users: new_users
      }
    end

    private

    def active_users
      today = @as_of.to_date
      mau = distinct_visitors((today - (STICKINESS_DAYS - 1))..today)
      daily_total =
        visits.where(visited_at: (today - (STICKINESS_DAYS - 1))..today).count
      dau_average = (daily_total.to_f / STICKINESS_DAYS).round(2)

      {
        window_active_users: window_active_users,
        dau_average_30d: dau_average,
        wau: distinct_visitors((today - 6)..today),
        mau: mau,
        stickiness: rate(dau_average, mau)
      }
    end

    def contributors
      active_ids = visits.where(visited_at: window_dates).select(:user_id)
      posts =
        contribution_posts.where(posts: { created_at: @since..@as_of }).where(
          user_id: active_ids
        )
      active = window_active_users
      contributor_count = posts.distinct.count("posts.user_id")

      {
        active_users: active,
        contributors: contributor_count,
        topic_starters:
          posts.where(post_number: 1).distinct.count("posts.user_id"),
        repliers:
          posts.where("posts.post_number > 1").distinct.count("posts.user_id"),
        contributor_rate: rate(contributor_count, active)
      }
    end

    def new_users
      result = {
        signups_in_window: human_users.where(created_at: @since..@as_of).count
      }

      RETURN_HORIZONS.each do |key, horizon|
        cohort = cohort_for(horizon[:mature_after])
        returned =
          cohort.where(
            <<~SQL.squish,
              EXISTS (
                SELECT 1 FROM user_visits retention_visits
                WHERE retention_visits.user_id = users.id
                  AND retention_visits.visited_at
                    BETWEEN DATE(users.created_at) + :from_day
                    AND DATE(users.created_at) + :to_day
              )
            SQL
            from_day: horizon[:from_day],
            to_day: horizon[:to_day]
          )
        result[key] = cohort_summary(
          horizon[:mature_after],
          cohort,
          returned,
          :returned,
          :return_rate
        )
      end

      cohort = cohort_for(FIRST_CONTRIBUTION_DAYS)
      contributed =
        cohort.where(
          <<~SQL.squish,
            EXISTS (
              SELECT 1 FROM posts first_posts
              INNER JOIN topics first_topics
                ON first_topics.id = first_posts.topic_id
              WHERE first_posts.user_id = users.id
                AND first_posts.deleted_at IS NULL
                AND first_posts.post_type = :regular
                AND first_topics.archetype = :archetype
                AND first_topics.deleted_at IS NULL
                AND first_posts.created_at
                  BETWEEN users.created_at
                  AND users.created_at + make_interval(days => :days)
            )
          SQL
          regular: Post.types[:regular],
          archetype: Archetype.default,
          days: FIRST_CONTRIBUTION_DAYS
        )
      result[:first_contribution_7d] = cohort_summary(
        FIRST_CONTRIBUTION_DAYS,
        cohort,
        contributed,
        :contributed,
        :contribution_rate
      )

      result
    end

    def cohort_summary(mature_after, cohort, matched, count_key, rate_key)
      finish = @as_of - mature_after.days
      size = cohort.count
      limited = size.positive? && AggregatePrivacy.suppressed?(size)
      matched_count = limited ? nil : matched.count

      {
        :cohort_starts_at => (finish - @window_length).iso8601,
        :cohort_ends_at => finish.iso8601,
        :signups => size,
        count_key => matched_count,
        rate_key => limited ? nil : rate(matched_count, size),
        :limited => limited
      }
    end

    def cohort_for(mature_after)
      finish = @as_of - mature_after.days
      human_users.where(created_at: (finish - @window_length)..finish)
    end

    def window_active_users
      @window_active_users ||= distinct_visitors(window_dates)
    end

    def distinct_visitors(dates)
      visits.where(visited_at: dates).distinct.count(:user_id)
    end

    def window_dates
      @since.to_date..@as_of.to_date
    end

    def visits
      UserVisit.where(user_id: human_users.select(:id))
    end

    def human_users
      User.real.where(staged: false)
    end

    def contribution_posts
      Post
        .joins(:topic)
        .where(topics: { archetype: Archetype.default, deleted_at: nil })
        .where(
          posts: {
            post_type: Post.types[:regular],
            hidden: false,
            deleted_at: nil
          }
        )
        .where("posts.user_id > 0")
    end

    def rate(numerator, denominator)
      return 0.0 if denominator.to_i.zero? || numerator.nil?

      (numerator.to_f / denominator).round(4)
    end
  end
end
