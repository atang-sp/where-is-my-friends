# frozen_string_literal: true

RSpec.describe WhereIsMyFriends::ContentCoverage do
  let(:as_of) { Time.zone.parse("2026-08-10 12:00:00") }
  let(:since) { as_of - 30.days }

  fab!(:author, :user)
  fab!(:responder, :user)
  fab!(:second_responder, :user)
  fab!(:public_category, :category)
  fab!(:members_category) do
    category = Fabricate(:category)
    category.set_permissions(trust_level_1: :full)
    category.save!
    category
  end
  fab!(:private_group, :group)
  fab!(:private_category) { Fabricate(:private_category, group: private_group) }
  fab!(:dynamics_category, :category)

  def topic_in(category, created_at:, user: author)
    Fabricate(
      :topic,
      user: user,
      category: category,
      created_at: Time.zone.parse(created_at)
    )
  end

  def post_in(topic, user:, post_number:, created_at:)
    Fabricate(
      :post,
      topic: topic,
      user: user,
      post_number: post_number,
      created_at: Time.zone.parse(created_at)
    )
  end

  before do
    SiteSetting.where_is_my_friends_dynamics_category_id = dynamics_category.id

    public_topic = topic_in(public_category, created_at: "2026-08-01 12:00:00")
    post_in(
      public_topic,
      user: responder,
      post_number: 2,
      created_at: "2026-08-02 12:00:00"
    )
    post_in(
      public_topic,
      user: author,
      post_number: 3,
      created_at: "2026-08-03 12:00:00"
    )

    members_topic =
      topic_in(members_category, created_at: "2026-08-02 12:00:00")
    post_in(
      members_topic,
      user: responder,
      post_number: 2,
      created_at: "2026-08-03 12:00:00"
    )
    post_in(
      members_topic,
      user: second_responder,
      post_number: 3,
      created_at: "2026-08-04 12:00:00"
    )

    older_members_topic =
      topic_in(members_category, created_at: "2026-06-01 12:00:00")
    post_in(
      older_members_topic,
      user: second_responder,
      post_number: 2,
      created_at: "2026-08-05 12:00:00"
    )

    private_topic =
      topic_in(private_category, created_at: "2026-08-03 12:00:00")
    post_in(
      private_topic,
      user: responder,
      post_number: 2,
      created_at: "2026-08-04 12:00:00"
    )

    dynamic_topic =
      topic_in(dynamics_category, created_at: "2026-08-04 12:00:00")
    post_in(
      dynamic_topic,
      user: responder,
      post_number: 2,
      created_at: "2026-08-05 12:00:00"
    )

    topic_in(
      public_category,
      user: Discourse.system_user,
      created_at: "2026-08-05 12:00:00"
    )
  end

  it "splits topics and replies by audience scope" do
    coverage = described_class.new(since:, as_of:).call

    expect(coverage[:dynamics_category_excluded]).to eq(true)
    expect(coverage.dig(:scopes, "public")).to eq(
      topics_created: 1,
      unique_topic_authors: 1,
      replies: 1,
      unique_repliers: 1,
      replies_on_older_topics: 0,
      author_follow_up_posts: 1
    )
    expect(coverage.dig(:scopes, "members")).to eq(
      topics_created: 1,
      unique_topic_authors: 1,
      replies: 3,
      unique_repliers: 2,
      replies_on_older_topics: 1,
      author_follow_up_posts: 0
    )
    expect(coverage.dig(:scopes, "group_private")).to eq(
      topics_created: 1,
      unique_topic_authors: 1,
      replies: 1,
      unique_repliers: 1,
      replies_on_older_topics: 0,
      author_follow_up_posts: 0
    )
    expect(coverage[:community]).to eq(
      topics_created: 2,
      replies: 4,
      unique_repliers: 2,
      author_follow_up_posts: 1,
      replies_on_older_topics: 1
    )
    expect(coverage[:public_share]).to eq(topics: 0.5, replies: 0.25)
  end

  it "keeps personal dynamics out of the public content supply baseline" do
    supply =
      WhereIsMyFriends::GrowthReport
        .new(since:, as_of:)
        .call
        .fetch(:content_supply)

    expect(supply[:public_topics_created]).to eq(2)
    expect(supply[:human_topics_created]).to eq(1)
    expect(supply[:unique_human_repliers]).to eq(1)
  end
end
