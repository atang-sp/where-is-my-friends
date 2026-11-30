# frozen_string_literal: true

RSpec.describe WhereIsMyFriends::PracticeInvitationEligibility do
  fab!(:sender) { Fabricate(:user, trust_level: TrustLevel[1]) }
  fab!(:recipient_a) { Fabricate(:user, trust_level: TrustLevel[1]) }
  fab!(:recipient_b) { Fabricate(:user, trust_level: TrustLevel[1]) }
  fab!(:tag)

  before do
    SiteSetting.where_is_my_friends_enabled = true
    SiteSetting.where_is_my_friends_practice_invitations_enabled = true
    SiteSetting.where_is_my_friends_interest_onboarding_enabled = true
    SiteSetting.hide_new_user_profiles = false

    [sender, recipient_a, recipient_b].each do |member|
      member.user_option.update!(
        allow_private_messages: true,
        where_is_my_friends_accept_practice_invitations: true,
      )
    end
  end

  it "uses BulkContext to resolve availability without N+1 queries even when sender has no profile" do
    result =
      described_class.bulk_availability(sender: sender, recipients: [recipient_a, recipient_b])

    expect(result.keys).to contain_exactly(recipient_a.id, recipient_b.id)
    expect(result[recipient_a.id]).to include(can_invite: true, common_interests: [])

    context =
      described_class::BulkContext.build(sender: sender, recipients: [recipient_a, recipient_b])
    expect(context.sender_profile).to be_nil

    eligibility = described_class.new(sender: sender, recipient: recipient_a, bulk_context: context)
    queries =
      track_sql_queries do
        expect(eligibility.can_invite?).to eq(true)
        expect(eligibility.common_interests).to eq([])
      end

    expect(
      queries.grep(/where_is_my_friends_interest_profiles|muted_users|ignored_users/),
    ).to be_empty
  end

  it "batches UserCommScreener checks in BulkContext for PM disallowance" do
    recipient_b.user_option.update!(allow_private_messages: false)

    result =
      described_class.bulk_availability(sender: sender, recipients: [recipient_a, recipient_b])

    expect(result[recipient_a.id][:can_invite]).to eq(true)
    expect(result[recipient_b.id][:can_invite]).to eq(false)
  end

  it "batches Chat DM and PM eligibility checks without per-recipient queries when chat is enabled" do
    SiteSetting.chat_enabled = true
    if defined?(::Chat::CreateDirectMessageChannel)
      SiteSetting.direct_message_enabled_groups = Group::AUTO_GROUPS[:trust_level_0].to_s
      SiteSetting.chat_allowed_groups = Group::AUTO_GROUPS[:trust_level_0].to_s
    end
    [sender, recipient_a, recipient_b].each do |member|
      member.user_option.update!(chat_enabled: true)
      member.reload
    end
    Group.refresh_automatic_groups!

    context =
      described_class::BulkContext.build(sender: sender, recipients: [recipient_a, recipient_b])
    eligibility = described_class.new(sender: sender, recipient: recipient_a, bulk_context: context)

    queries =
      track_sql_queries do
        expect(eligibility.can_invite?).to eq(true)
        expect(eligibility.preferred_channel_mode).to be_present
        expect(eligibility.common_interests).to eq([])
      end

    expect(
      queries.grep(/where_is_my_friends_interest_profiles|muted_users|ignored_users|group_users/),
    ).to be_empty
  end

  it "shares common interests and blocked status via BulkContext" do
    sender_profile =
      WhereIsMyFriendsInterestProfile.create!(
        user: sender,
        purpose: "connect",
        personalization_enabled: true,
        recommendable: true,
        show_interests_publicly: true,
        completed_at: Time.current,
      )
    sender_profile.interests.create!(tag: tag, position: 0)

    recipient_profile =
      WhereIsMyFriendsInterestProfile.create!(
        user: recipient_a,
        purpose: "connect",
        personalization_enabled: true,
        recommendable: true,
        show_interests_publicly: true,
        completed_at: Time.current,
      )
    recipient_profile.interests.create!(tag: tag, position: 0)

    MutedUser.create!(user: sender, muted_user: recipient_b)

    result =
      described_class.bulk_availability(sender: sender, recipients: [recipient_a, recipient_b])

    expect(result[recipient_a.id][:can_invite]).to eq(true)
    expect(result[recipient_a.id][:common_interests].map(&:id)).to eq([tag.id])
    expect(result[recipient_b.id][:can_invite]).to eq(false)
  end
end
