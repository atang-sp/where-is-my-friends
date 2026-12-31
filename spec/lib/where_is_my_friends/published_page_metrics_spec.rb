# frozen_string_literal: true

RSpec.describe WhereIsMyFriends::PublishedPageMetrics do
  let(:as_of) { Time.zone.parse("2026-12-30 12:00:00") }
  let(:since) { as_of - 7.days }

  fab!(:author) { Fabricate(:user, trust_level: TrustLevel[2]) }
  fab!(:member, :user)
  fab!(:public_topic) do
    Fabricate(
      :topic,
      user: author,
      title: "《公开连载试读》 第一章至第五章完整目录导览"
    )
  end
  fab!(:private_topic) do
    Fabricate(
      :topic,
      user: author,
      title: "《私密连载测试》 仅限内部预览的私密测试主题"
    )
  end

  before do
    SiteSetting.where_is_my_friends_enabled = true
    PublishedPage.create!(
      topic: public_topic,
      slug: "public-serial-metrics",
      public: true
    )
    PublishedPage.create!(
      topic: private_topic,
      slug: "private-serial-metrics",
      public: false
    )

    TopicViewItem.add(public_topic.id, "203.0.113.10", nil)
    TopicViewItem.add(public_topic.id, "203.0.113.11", member.id)
    TopicViewItem.add(private_topic.id, "203.0.113.12", nil)
    TopicViewItem
      .where(topic_id: [public_topic.id, private_topic.id])
      .update_all(viewed_at: as_of.to_date - 1)
  end

  it "aggregates public published-page views and daily CTA clicks without PII" do
    described_class.record_cta_click!("unlock", at: as_of - 1.day)
    described_class.record_cta_click!("unlock", at: as_of)
    described_class.record_cta_click!("discussion", at: as_of)
    described_class.record_cta_click!("unlock", at: since - 2.days)
    described_class.record_cta_click!("invalid_target", at: as_of)

    metrics = described_class.new(since: since, as_of: as_of).call

    expect(metrics).to eq(
      public_pages_total: 1,
      anonymous_views: 1,
      member_views: 1,
      unlock_cta_clicks: 2,
      discussion_cta_clicks: 1,
      total_cta_clicks: 3
    )
  end
end
