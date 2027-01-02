# frozen_string_literal: true

RSpec.describe WhereIsMyFriends::LikePushNotifications do
  fab!(:author, :user)
  fab!(:liker, :user)
  fab!(:topic) { Fabricate(:topic, user: author) }
  fab!(:post) { Fabricate(:post, topic: topic, user: author) }

  before do
    SiteSetting.where_is_my_friends_enabled = true
    SiteSetting.where_is_my_friends_like_push_notifications_enabled = true
    author.user_option.update!(
      like_notification_frequency:
        UserOption.like_notification_frequency_type[:always]
    )
  end

  def build_like_notification(
    user: author,
    target_post: post,
    actor: liker,
    read: false,
    notification_type: Notification.types[:liked],
    topic_id: target_post.topic_id,
    post_number: target_post.post_number,
    extra_data: {}
  )
    data = {
      topic_title: target_post.topic.title,
      original_post_id: target_post.id,
      original_post_type: target_post.post_type,
      original_username: actor.username,
      display_username: actor.username
    }.merge(extra_data)

    Notification.new(
      user: user,
      notification_type: notification_type,
      topic_id: topic_id,
      post_number: post_number,
      read: read,
      data: data.to_json
    )
  end

  it "dispatches a notification alert when a post is liked" do
    allow(PostAlerter).to receive(:create_notification_alert)
    PostActionNotifier.enable

    begin
      PostActionCreator.like(liker, post)
    ensure
      PostActionNotifier.disable
    end

    expect(PostAlerter).to have_received(:create_notification_alert).with(
      user: author,
      post: post,
      notification_type: Notification.types[:liked],
      username: liker.username
    )
  end

  it "resolves liked_consolidated notifications via original_post_id when topic and post number are nil" do
    allow(PostAlerter).to receive(:create_notification_alert)
    notification =
      build_like_notification(
        notification_type: Notification.types[:liked_consolidated],
        topic_id: nil,
        post_number: nil,
        extra_data: {
          username: liker.username,
          count: 4
        }
      )

    expect(described_class.handle(notification)).to eq(true)
    expect(PostAlerter).to have_received(:create_notification_alert).with(
      user: author,
      post: post,
      notification_type: Notification.types[:liked_consolidated],
      username: liker.username
    )
  end

  it "handles reaction notifications only when original_post_id is present" do
    reaction_type = Notification.types[:reaction]
    skip "reaction notification type not defined" if reaction_type.blank?

    allow(PostAlerter).to receive(:create_notification_alert)

    fresh = build_like_notification(notification_type: reaction_type)
    expect(described_class.handle(fresh)).to eq(true)
    expect(PostAlerter).to have_received(:create_notification_alert).with(
      user: author,
      post: post,
      notification_type: reaction_type,
      username: liker.username
    )

    refreshed =
      Notification.new(
        user: author,
        notification_type: reaction_type,
        topic_id: post.topic_id,
        post_number: post.post_number,
        read: false,
        data: {
          topic_title: post.topic.title,
          display_username: liker.username,
          username: liker.username,
          count: 1
        }.to_json
      )
    expect(described_class.handle(refreshed)).to eq(false)
    expect(PostAlerter).to have_received(:create_notification_alert).once
  end

  it "skips alerts when either plugin setting is disabled" do
    allow(PostAlerter).to receive(:create_notification_alert)
    notification = build_like_notification

    SiteSetting.where_is_my_friends_like_push_notifications_enabled = false
    expect(described_class.handle(notification)).to eq(false)

    SiteSetting.where_is_my_friends_like_push_notifications_enabled = true
    SiteSetting.where_is_my_friends_enabled = false
    expect(described_class.handle(notification)).to eq(false)

    expect(PostAlerter).not_to have_received(:create_notification_alert)
  end

  it "skips already read notifications" do
    allow(PostAlerter).to receive(:create_notification_alert)
    notification = build_like_notification(read: true)

    expect(described_class.handle(notification)).to eq(false)
    expect(PostAlerter).not_to have_received(:create_notification_alert)
  end

  it "skips ineligible recipients (never frequency, suspended, inactive, or do not disturb)" do
    allow(PostAlerter).to receive(:create_notification_alert)
    notification = build_like_notification

    author.user_option.update!(
      like_notification_frequency:
        UserOption.like_notification_frequency_type[:never]
    )
    expect(described_class.handle(notification)).to eq(false)

    author.user_option.update!(
      like_notification_frequency:
        UserOption.like_notification_frequency_type[:always]
    )
    author.update!(suspended_till: 1.week.from_now)
    expect(described_class.handle(notification)).to eq(false)

    author.update!(suspended_till: nil, active: false)
    expect(described_class.handle(notification)).to eq(false)

    author.update!(active: true)
    DoNotDisturbTiming.create!(
      user: author,
      starts_at: 10.minutes.ago,
      ends_at: 1.hour.from_now
    )
    expect(described_class.handle(notification)).to eq(false)

    expect(PostAlerter).not_to have_received(:create_notification_alert)
  end

  it "skips trashed posts, restricted posts, and self notifications" do
    allow(PostAlerter).to receive(:create_notification_alert)

    restricted_group = Fabricate(:group)
    private_category = Fabricate(:private_category, group: restricted_group)
    private_topic = Fabricate(:topic, category: private_category, user: liker)
    private_post = Fabricate(:post, topic: private_topic, user: liker)
    expect(
      described_class.handle(build_like_notification(target_post: private_post))
    ).to eq(false)

    expect(described_class.handle(build_like_notification(actor: author))).to eq(
      false
    )

    post.trash!
    expect(described_class.handle(build_like_notification)).to eq(false)

    expect(PostAlerter).not_to have_received(:create_notification_alert)
  end

  it "rescues unexpected errors without raising" do
    allow(PostAlerter).to receive(:create_notification_alert).and_raise(
      StandardError,
      "boom"
    )
    allow(Rails.logger).to receive(:warn)

    expect(described_class.handle(build_like_notification)).to eq(false)
    expect(Rails.logger).to have_received(:warn).with(
      /WhereIsMyFriends::LikePushNotifications failed: StandardError: boom/
    )
  end

  it "renders push notification titles without missing translations in en and zh_CN" do
    types = %i[liked liked_consolidated]
    types << :reaction if Notification.types[:reaction].present?

    %i[en zh_CN].each do |locale|
      I18n.with_locale(locale) do
        types.each do |type_name|
          title =
            PushNotificationPusher.title(
              notification_type: Notification.types[type_name],
              username: liker.username,
              topic_title: topic.title
            )
          expect(title).to be_present
          expect(title).not_to include("translation missing")
          expect(title).to include(liker.username)
        end
      end
    end
  end
end
