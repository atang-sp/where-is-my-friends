# frozen_string_literal: true

class WhereIsMyFriendsEvent < ActiveRecord::Base
  EVENT_NAMES = %w[
    page_view
    directory_viewed
    setup_started
    city_previewed
    radius_confirmed
    location_saved
    results_viewed
    profile_clicked
    message_started
    local_topics_clicked
    local_topic_opened
    local_topic_interacted
    notification_opened
    location_removed
    interest_prompt_viewed
    interest_onboarding_viewed
    interest_onboarding_completed
    interest_onboarding_skipped
    recommended_topic_opened
    recommended_user_opened
    recommended_user_profile_opened
    recommended_user_related_topic_opened
    recommended_user_invite_started
    recommended_interest_opened
    recommendation_impression
    recommendation_dismissed
    recommendation_panel_expanded
    recommendation_panel_collapsed
    recommendation_group_selected
    recommendation_refreshed
    local_callout_viewed
    local_callout_opened
    local_callout_dismissed
    local_callout_location_saved
    personalization_disabled
    dynamics_profile_viewed
    recent_dynamics_viewed
    dynamic_opened
    dynamic_reaction_added
    dynamic_reaction_changed
    dynamic_reaction_removed
    recommended_user_dynamic_opened
    first_connection_card_viewed
    first_connection_card_dismissed
    first_connection_onboarding_opened
    first_connection_invitation_opened
    first_connection_conversation_opened
    first_connection_topic_opened
    first_connection_person_opened
    first_connection_dynamic_opened
    first_connection_local_opened
    first_connection_recommendations_opened
    user_tag_proposed
    user_tag_approved
    user_tag_rejected
    user_tag_removed
    user_tag_endorsed
    user_tag_endorsement_removed
    practice_invitation_completed
    practice_invitation_reminder_sent
    practice_invitation_pm_fallback
  ].freeze
  LOCATION_MODES = %w[city gps map].freeze
  RESULT_BUCKETS = %w[zero one_to_four five_to_nineteen twenty_plus].freeze
  SURFACES = %w[homepage category interest_page topic_footer profile].freeze
  RECOMMENDATION_GROUPS = %w[topics people interests dynamics].freeze
  CANDIDATE_SOURCES = %w[interest behavior city relationship_bridge exploration].freeze
  RANK_BUCKETS = %w[one_to_two three_to_five six_plus].freeze
  ALGORITHM_VERSIONS = %w[participation_v1 first_connection_v1].freeze

  belongs_to :user

  validates :event_name, inclusion: { in: EVENT_NAMES }
  validates :location_mode, inclusion: { in: LOCATION_MODES }, allow_nil: true
  validates :result_bucket, inclusion: { in: RESULT_BUCKETS }, allow_nil: true
  validates :surface, inclusion: { in: SURFACES }, allow_nil: true
  validates :recommendation_group, inclusion: { in: RECOMMENDATION_GROUPS }, allow_nil: true
  validates :candidate_source, inclusion: { in: CANDIDATE_SOURCES }, allow_nil: true
  validates :rank_bucket, inclusion: { in: RANK_BUCKETS }, allow_nil: true
  validates :algorithm_version, inclusion: { in: ALGORITHM_VERSIONS }, allow_nil: true

  def self.result_bucket(count)
    value = count.to_i
    return "zero" if value.zero?
    return "one_to_four" if value < 5
    return "five_to_nineteen" if value < 20

    "twenty_plus"
  end

  def self.rank_bucket(rank)
    value = Integer(rank, exception: false)
    return if value.nil? || value < 1

    return "one_to_two" if value <= 2
    return "three_to_five" if value <= 5

    "six_plus"
  end

  def self.aggregate(since: 30.days.ago, as_of: Time.current)
    WhereIsMyFriends::FunnelMetrics.new(since: since, as_of: as_of).call
  end
end

# == Schema Information
#
# Table name: where_is_my_friends_events
#
#  id                   :bigint           not null, primary key
#  algorithm_version    :string
#  candidate_source     :string
#  event_name           :string           not null
#  has_dynamic_preview  :boolean
#  location_mode        :string
#  rank_bucket          :string
#  recommendation_group :string
#  result_bucket        :string
#  surface              :string
#  created_at           :datetime         not null
#  updated_at           :datetime         not null
#  user_id              :integer          not null
#
# Indexes
#
#  idx_wimf_events_created_at_event_name                          (created_at,event_name)
#  index_where_is_my_friends_events_on_event_name_and_created_at  (event_name,created_at)
#  index_where_is_my_friends_events_on_user_id_and_created_at     (user_id,created_at)
#  index_wimf_events_on_name_dynamic_preview_created_at           (event_name,has_dynamic_preview,created_at)
#  index_wimf_events_on_name_surface_created_at                   (event_name,surface,created_at)
#  index_wimf_events_on_name_surface_group_created_at             (event_name,surface,recommendation_group,created_at)
#
# Foreign Keys
#
#  fk_rails_...  (user_id => users.id) ON DELETE => cascade
#
