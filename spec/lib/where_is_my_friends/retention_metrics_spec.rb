# frozen_string_literal: true

RSpec.describe WhereIsMyFriends::RetentionMetrics do
  let(:as_of) { Time.zone.parse("2026-08-31 12:00:00") }
  let(:since) { as_of - 30.days }

  def at(value)
    Time.zone.parse(value)
  end

  def visit(user, date)
    UserVisit.create!(user_id: user.id, visited_at: Date.parse(date))
  end

  # Signed up inside the d7 and d30 cohorts; returns on day 2 and day 19.
  fab!(:returning_member) do
    Fabricate(:user, created_at: Time.zone.parse("2026-08-01 10:00:00"))
  end
  # Signed up inside the d7 cohort; only visits on day 0 and day 13.
  fab!(:fading_member) do
    Fabricate(:user, created_at: Time.zone.parse("2026-08-02 10:00:00"))
  end
  # Signed up inside the d30 cohort only; never returns.
  fab!(:lost_member) do
    Fabricate(:user, created_at: Time.zone.parse("2026-07-10 10:00:00"))
  end
  fab!(:veteran) do
    Fabricate(:user, created_at: Time.zone.parse("2025-01-01 10:00:00"))
  end

  before do
    SiteSetting.where_is_my_friends_aggregate_privacy_threshold = 2

    visit(returning_member, "2026-08-03")
    visit(returning_member, "2026-08-20")
    visit(fading_member, "2026-08-02")
    visit(fading_member, "2026-08-15")
    visit(veteran, "2026-08-30")
    visit(veteran, "2026-08-31")

    old_topic =
      Fabricate(:topic, user: veteran, created_at: at("2026-07-20 12:00:00"))
    Fabricate(
      :post,
      topic: old_topic,
      user: returning_member,
      post_number: 2,
      created_at: at("2026-08-05 12:00:00")
    )

    new_topic =
      Fabricate(:topic, user: veteran, created_at: at("2026-08-30 12:00:00"))
    Fabricate(
      :post,
      topic: new_topic,
      user: veteran,
      post_number: 1,
      created_at: at("2026-08-30 12:00:00")
    )

    private_message =
      Fabricate(
        :private_message_topic,
        user: fading_member,
        created_at: at("2026-08-03 12:00:00")
      )
    Fabricate(
      :post,
      topic: private_message,
      user: fading_member,
      post_number: 1,
      created_at: at("2026-08-03 12:00:00")
    )
  end

  it "reports active users, contributors, and new-user retention cohorts" do
    metrics = described_class.new(since:, as_of:).call

    expect(metrics[:active_users]).to eq(
      window_active_users: 3,
      dau_average_30d: 0.2,
      wau: 1,
      mau: 3,
      stickiness: 0.0667
    )
    expect(metrics[:contributors]).to eq(
      active_users: 3,
      contributors: 2,
      topic_starters: 1,
      repliers: 1,
      contributor_rate: 0.6667
    )

    new_users = metrics[:new_users]
    expect(new_users[:signups_in_window]).to eq(1)
    expect(new_users[:d7]).to include(
      signups: 2,
      returned: 1,
      return_rate: 0.5,
      limited: false,
      cohort_ends_at: (as_of - 7.days).iso8601
    )
    expect(new_users[:d30]).to include(
      signups: 2,
      returned: 1,
      return_rate: 0.5,
      limited: false
    )
    expect(new_users[:first_contribution_7d]).to include(
      signups: 2,
      contributed: 1,
      contribution_rate: 0.5,
      limited: false
    )
  end

  it "masks small cohorts below the aggregate privacy threshold" do
    SiteSetting.where_is_my_friends_aggregate_privacy_threshold = 3

    d7 = described_class.new(since:, as_of:).call.dig(:new_users, :d7)

    expect(d7).to include(
      signups: 2,
      returned: nil,
      return_rate: nil,
      limited: true
    )
  end

  it "is wired into the growth report with daily active users" do
    report = WhereIsMyFriends::GrowthReport.new(since:, as_of:).call

    expect(report[:retention][:active_users][:mau]).to eq(3)
    expect(report[:daily].find { |row| row[:date] == "2026-08-31" }).to include(
      active_users: 1
    )
  end
end
