# frozen_string_literal: true

RSpec.describe WhereIsMyFriends::EventsController do
  fab!(:user)

  before { SiteSetting.where_is_my_friends_enabled = true }

  describe "POST /where-is-my-friends/events.json" do
    it "requires login" do
      post "/where-is-my-friends/events.json",
           params: {
             event_name: "page_view"
           }

      expect(response.status).to eq(403)
    end

    it "records an allowlisted event without accepting location data" do
      sign_in(user)

      post "/where-is-my-friends/events.json",
           params: {
             event_name: "results_viewed",
             location_mode: "city",
             result_count: 7,
             city: "上海",
             latitude: 31.2304
           }

      expect(response.status).to eq(200)
      event = WhereIsMyFriendsEvent.last
      expect(event).to have_attributes(
        user_id: user.id,
        event_name: "results_viewed",
        location_mode: "city",
        result_bucket: "five_to_nineteen"
      )
      expect(event.attributes).not_to include("city", "latitude")
    end

    it "records a coarse recommendation impression without a target identifier" do
      sign_in(user)

      post "/where-is-my-friends/events.json",
           params: {
             event_name: "recommendation_impression",
             surface: "homepage",
             recommendation_group: "topics",
             candidate_source: "interest",
             rank: 2,
             algorithm_version: "participation_v1",
             result_count: 8,
             target_id: 99_999,
             topic_id: 88_888
           }

      expect(response.status).to eq(200)
      expect(WhereIsMyFriendsEvent.last).to have_attributes(
        user_id: user.id,
        event_name: "recommendation_impression",
        surface: "homepage",
        recommendation_group: "topics",
        candidate_source: "interest",
        rank_bucket: "one_to_two",
        algorithm_version: "participation_v1",
        result_bucket: "five_to_nineteen"
      )
      expect(WhereIsMyFriendsEvent.column_names).not_to include(
        "target_id",
        "topic_id",
        "post_id",
        "recommended_user_id"
      )
    end

    it "records a target-free first connection action" do
      sign_in(user)

      post "/where-is-my-friends/events.json",
           params: {
             event_name: "first_connection_topic_opened",
             surface: "homepage",
             recommendation_group: "topics",
             algorithm_version: "first_connection_v1",
             topic_id: 88_888,
             title: "private target title"
           }

      expect(response.status).to eq(200)
      expect(WhereIsMyFriendsEvent.last).to have_attributes(
        user_id: user.id,
        event_name: "first_connection_topic_opened",
        surface: "homepage",
        recommendation_group: "topics",
        algorithm_version: "first_connection_v1"
      )
      expect(WhereIsMyFriendsEvent.column_names).not_to include(
        "topic_id",
        "title"
      )
    end

    it "records only boolean dynamic-preview context without content or identity" do
      sign_in(user)

      post "/where-is-my-friends/events.json",
           params: {
             event_name: "recommended_user_dynamic_opened",
             surface: "homepage",
             recommendation_group: "people",
             has_dynamic_preview: true,
             dynamic_id: 99_999,
             author_id: 88_888,
             username: "private-name",
             raw: "private content"
           }

      expect(response.status).to eq(200)
      expect(WhereIsMyFriendsEvent.last).to have_attributes(
        user_id: user.id,
        event_name: "recommended_user_dynamic_opened",
        surface: "homepage",
        recommendation_group: "people",
        has_dynamic_preview: true
      )
      expect(WhereIsMyFriendsEvent.column_names).not_to include(
        "dynamic_id",
        "author_id",
        "username",
        "raw"
      )
    end

    it "applies the per-user event rate limit" do
      limiter = instance_double(RateLimiter, performed!: true)
      allow(RateLimiter).to receive(:new).and_call_original
      allow(RateLimiter).to receive(:new).with(
        user,
        "where-is-my-friends-events",
        WhereIsMyFriends::EventsController::RATE_LIMIT_PER_HOUR,
        1.hour
      ).and_return(limiter)
      sign_in(user)

      post "/where-is-my-friends/events.json",
           params: {
             event_name: "page_view"
           }

      expect(response.status).to eq(200)
      expect(RateLimiter).to have_received(:new).with(
        user,
        "where-is-my-friends-events",
        WhereIsMyFriends::EventsController::RATE_LIMIT_PER_HOUR,
        1.hour
      )
      expect(limiter).to have_received(:performed!)
    end

    it "rejects unknown event names" do
      sign_in(user)

      post "/where-is-my-friends/events.json",
           params: {
             event_name: "coordinate_copied"
           }

      expect(response.status).to eq(422)
      expect(WhereIsMyFriendsEvent.count).to eq(0)
    end
  end

  describe "GET /where-is-my-friends/debug-stats.json" do
    it "allows only administrators and returns aggregate funnel metrics" do
      sign_in(user)
      get "/where-is-my-friends/debug-stats.json"
      expect(response.status).to eq(403)

      admin = Fabricate(:admin)
      sign_in(admin)
      WhereIsMyFriendsEvent.create!(user: admin, event_name: "page_view")

      get "/where-is-my-friends/debug-stats.json"

      expect(response.status).to eq(200)
      expect(response.parsed_body).to include(
        "period",
        "connections",
        "content_supply",
        "daily"
      )
      expect(response.parsed_body.fetch("funnel")).to include(
        "unique_page_visitors" => 1
      )
      expect(response.parsed_body.fetch("funnel")).to include("mature_cohorts")
    end

    it "returns no invitation, participant, interest, PM, or content identifiers" do
      freeze_time(Time.zone.parse("2026-08-31 12:00:00"))
      SiteSetting.where_is_my_friends_aggregate_privacy_threshold = 3
      admin = Fabricate(:admin)
      invitations =
        3.times.map do
          WhereIsMyFriendsPracticeInvitation.create!(
            sender: Fabricate(:user),
            recipient: Fabricate(:user),
            interest_name: "never-expose-interest-name",
            note: "never expose this invitation note",
            created_at: 2.days.ago
          )
        end
      sign_in(admin)

      get "/where-is-my-friends/debug-stats.json"

      expect(response.status).to eq(200)
      connections = response.parsed_body.fetch("connections")
      forbidden_keys = %w[
        id
        invitation_id
        sender_id
        recipient_id
        user_id
        username
        user_pair
        tag_id
        interest
        interest_name
        pm_topic_id
        topic_id
        post_id
        raw
        note
        content
        city
        latitude
        longitude
        distance
      ]
      keys = connections.to_json.scan(/"([^"]+)":/).flatten

      expect(keys & forbidden_keys).to be_empty
      expect(connections.to_json).not_to include(
        "never-expose-interest-name",
        "never expose this invitation note",
        *invitations.flat_map do |invitation|
          [invitation.sender.username, invitation.recipient.username]
        end
      )
    end

    it "supports approved report windows and breaks location totals down by mode" do
      freeze_time(Time.zone.parse("2026-07-11 12:00:00"))
      admin = Fabricate(:admin)
      sign_in(admin)
      WhereIsMyFriendsEvent.create!(
        user: admin,
        event_name: "page_view",
        created_at: 8.days.ago
      )
      WhereIsMyFriendsEvent.create!(user: admin, event_name: "page_view")
      WhereIsMyFriendsEvent.create!(
        user: admin,
        event_name: "results_viewed",
        result_bucket: "one_to_four"
      )
      UserLocation.upsert_city_location(admin.id, city: "上海")

      get "/where-is-my-friends/debug-stats.json", params: { days: 7 }

      expect(response.parsed_body).to include("window_days" => 7)
      expect(response.parsed_body.fetch("funnel")).to include(
        "unique_page_visitors" => 1,
        "result_bucket_distribution" => {
          "one_to_four" => 1
        }
      )
      expect(response.parsed_body.fetch("locations")).to eq(
        "active" => {
          "total" => 1,
          "by_mode" => {
            "city" => 1
          }
        }
      )
    end
  end

  describe "GET /where-is-my-friends.json" do
    it "suppresses small participant counts" do
      SiteSetting.where_is_my_friends_aggregate_privacy_threshold = 3
      sign_in(user)
      UserLocation.upsert_city_location(Fabricate(:user).id, city: "上海")

      get "/where-is-my-friends.json"

      expect(response.parsed_body["active_participants"]).to eq(
        "suppressed" => true
      )
    end

    it "shows participant counts at or above the privacy threshold" do
      SiteSetting.where_is_my_friends_aggregate_privacy_threshold = 3
      sign_in(user)
      3.times do
        UserLocation.upsert_city_location(Fabricate(:user).id, city: "上海")
      end

      get "/where-is-my-friends.json"

      expect(response.parsed_body["active_participants"]).to include(
        "suppressed" => false,
        "count" => 3,
        "city_count" => 1
      )
    end
  end
end
