# frozen_string_literal: true

RSpec.describe WhereIsMyFriends::MemberJoinedNotifier do
  fab!(:joiner, :user)
  fab!(:recipient, :user)

  before do
    SiteSetting.where_is_my_friends_enabled = true
    SiteSetting.hide_new_user_profiles = false
    UserLocation.upsert_city_location(recipient.id, city: "上海")
  end

  it "notifies active same-city members" do
    expect {
      described_class.notify!(joiner: joiner, city: "上海", city_key: "上海")
    }.to change { recipient.notifications.count }.by(1)

    notification = recipient.notifications.last
    data = JSON.parse(notification.data)
    expect(notification.notification_type).to eq(Notification.types[:custom])
    expect(data["message"]).to eq(
      "where_is_my_friends.notification.member_joined"
    )
    expect(data["display_username"]).to eq(joiner.username)
    expect(data["city"]).to eq("上海")
    expect(data).to include(
      "where_is_my_friends" => true,
      "notification_source" => "same_city_join"
    )
  end

  it "skips recipients who disabled city notifications" do
    recipient.user_option.update!(where_is_my_friends_notify_city: false)

    expect {
      described_class.notify!(joiner: joiner, city: "上海", city_key: "上海")
    }.not_to change { recipient.notifications.count }
  end

  it "skips a recipient who cannot see the joining member's profile" do
    SiteSetting.allow_users_to_hide_profile = true
    joiner.user_option.update!(hide_profile: true)

    expect {
      described_class.notify!(joiner: joiner, city: "上海", city_key: "上海")
    }.not_to change { recipient.notifications.count }
  end

  it "caps notifications at three per recipient per day" do
    3.times do
      described_class.notify!(joiner: joiner, city: "上海", city_key: "上海")
    end

    expect {
      described_class.notify!(joiner: joiner, city: "上海", city_key: "上海")
    }.not_to change { recipient.notifications.count }
  end

  it "skips dormant recipients and links highlighted joiners directly" do
    dormant =
      Fabricate(:user, last_seen_at: 90.days.ago, created_at: 120.days.ago)
    UserLocation.upsert_city_location(dormant.id, city: "上海")
    recipient.update!(last_seen_at: 5.days.ago)

    expect {
      described_class.notify!(joiner: joiner, city: "上海", city_key: "上海")
    }.not_to change { dormant.notifications.count }

    notification =
      recipient
        .notifications
        .where(notification_type: Notification.types[:custom])
        .order(id: :desc)
        .first
    data = JSON.parse(notification.data)
    expect(data.fetch("action_url")).to eq(
      "/where-is-my-friends?notification=same_city_join&highlight=#{CGI.escape(joiner.username)}"
    )
  end
end
