# frozen_string_literal: true
RSpec.describe WhereIsMyFriends::PracticeInvitationsController do
  fab!(:sender, :user)
  fab!(:recipient, :user)
  fab!(:other_user, :user)
  fab!(:ruby_tag) { Fabricate(:tag, name: "ruby") }
  fab!(:design_tag) { Fabricate(:tag, name: "design") }

  before do
    SiteSetting.where_is_my_friends_enabled = true
    SiteSetting.where_is_my_friends_interest_onboarding_enabled = true
    SiteSetting.where_is_my_friends_practice_invitations_enabled = true
    SiteSetting.where_is_my_friends_practice_invitation_min_trust_level = 1
    SiteSetting.where_is_my_friends_practice_invitation_daily_limit = 5
    SiteSetting.tagging_enabled = true
    SiteSetting.hide_new_user_profiles = false

    sender.change_trust_level!(TrustLevel[1])
    recipient.change_trust_level!(TrustLevel[1])
    other_user.change_trust_level!(TrustLevel[1])
    sender.user_option.update!(where_is_my_friends_accept_practice_invitations: true)
    recipient.user_option.update!(where_is_my_friends_accept_practice_invitations: true)
    other_user.user_option.update!(where_is_my_friends_accept_practice_invitations: true)

    create_interest_profile(sender, ruby_tag)
    create_interest_profile(recipient, ruby_tag, public: true)
    create_interest_profile(other_user, ruby_tag, public: true)
    sign_in(sender)
  end

  it "creates one private, one-to-one invitation with optional scheduling context" do
    proposed_at = 2.days.from_now.change(sec: 0)

    expect do
      post "/where-is-my-friends/practice-invitations.json",
           params: {
             recipient_id: recipient.id,
             tag_id: ruby_tag.id,
             proposed_at: proposed_at.iso8601,
             note: "Bring one small kata.",
           }
    end.to change { WhereIsMyFriendsPracticeInvitation.count }.by(1)

    expect(response.status).to eq(200)
    invitation = WhereIsMyFriendsPracticeInvitation.last
    expect(invitation).to have_attributes(
      sender: sender,
      recipient: recipient,
      tag: ruby_tag,
      status: "pending",
      note: "Bring one small kata.",
      proposed_at: proposed_at,
      pm_topic_id: nil,
    )
    expect(response.parsed_body.dig("invitation", "preset_message")).to include("ruby")
    expect(
      Notification.exists?(user: recipient, notification_type: Notification.types[:custom]),
    ).to eq(true)
    expect(Topic.where(archetype: Archetype.private_message)).to be_empty
  end

  it "lets only the recipient accept and creates a PM when chat is disabled" do
    SiteSetting.chat_enabled = false if SiteSetting.respond_to?(:chat_enabled=)
    invitation = create_invitation
    sign_in(recipient)

    put "/where-is-my-friends/practice-invitations/#{invitation.id}/accept.json"

    expect(response.status).to eq(200)
    expect(invitation.reload).to have_attributes(
      status: "accepted",
      responded_at: be_present,
      pm_topic_id: be_present,
    )
    topic = Topic.find(invitation.pm_topic_id)
    expect(topic.archetype).to eq(Archetype.private_message)
    expect(topic.topic_allowed_users.pluck(:user_id)).to contain_exactly(sender.id, recipient.id)
    expect(topic.first_post.raw).to include("ruby")

    sign_in(other_user)
    put "/where-is-my-friends/practice-invitations/#{invitation.id}/accept.json"
    expect(response.status).to eq(404)
  end

  it "returns the same accepted conversation on a repeated accept" do
    SiteSetting.chat_enabled = false if SiteSetting.respond_to?(:chat_enabled=)
    invitation = create_invitation
    sign_in(recipient)

    put "/where-is-my-friends/practice-invitations/#{invitation.id}/accept.json"
    expect(response.status).to eq(200)
    pm_topic_id = invitation.reload.pm_topic_id

    expect {
      put "/where-is-my-friends/practice-invitations/#{invitation.id}/accept.json"
    }.not_to change { Topic.where(archetype: Archetype.private_message).count }

    expect(response.status).to eq(200)
    expect(response.parsed_body.dig("invitation", "pm_topic_id")).to eq(pm_topic_id)
  end

  it "rejects an accept while another acceptance claim is active" do
    invitation = create_invitation
    invitation.update_columns(accepting_at: Time.current)
    sign_in(recipient)

    put "/where-is-my-friends/practice-invitations/#{invitation.id}/accept.json"

    expect(response.status).to eq(422)
    expect(invitation.reload.status).to eq("pending")
    expect(Topic.where(archetype: Archetype.private_message)).to be_empty
  end

  it "resumes a claimed acceptance without creating a second PM" do
    SiteSetting.chat_enabled = false if SiteSetting.respond_to?(:chat_enabled=)
    invitation = create_invitation
    existing =
      PostCreator.create!(
        recipient,
        archetype: Archetype.private_message,
        target_usernames: sender.username,
        title: "Resume acceptance",
        raw: "Existing conversation",
      )
    invitation.update_columns(
      pm_topic_id: existing.topic_id,
      accepting_at: 6.minutes.ago,
    )
    sign_in(recipient)

    expect {
      put "/where-is-my-friends/practice-invitations/#{invitation.id}/accept.json"
    }.not_to change { Topic.where(archetype: Archetype.private_message).count }

    expect(response.status).to eq(200)
    expect(invitation.reload.status).to eq("accepted")
    expect(invitation.pm_topic_id).to eq(existing.topic_id)
  end

  it "saves recognized safety items and serializes them in responses" do
    post "/where-is-my-friends/practice-invitations.json",
         params: {
           recipient_id: recipient.id,
           tag_id: ruby_tag.id,
           safety_items: %w[ssc_consensus pure_practice unrecognized_flag],
         }

    expect(response.status).to eq(200)
    invitation = WhereIsMyFriendsPracticeInvitation.last
    expect(invitation.safety_items).to contain_exactly("ssc_consensus", "pure_practice")
    expect(response.parsed_body.dig("invitation", "safety_items")).to contain_exactly(
      "ssc_consensus",
      "pure_practice",
    )
  end

  it "embeds the structured safety agreement protocol into the accepted PM" do
    SiteSetting.chat_enabled = false if SiteSetting.respond_to?(:chat_enabled=)
    invitation = create_invitation(safety_items: %w[ssc_consensus pure_practice safeword_mechanism])
    sign_in(recipient)

    put "/where-is-my-friends/practice-invitations/#{invitation.id}/accept.json"

    expect(response.status).to eq(200)
    topic = Topic.find(invitation.reload.pm_topic_id)
    expect(topic.first_post.raw).to include("Practice Safety & Boundaries Protocol")
    expect(topic.first_post.raw).to include("SSC")
    expect(topic.first_post.raw).to include("Consensual Dynamics")
  end

  it "rechecks communication blocks before accepting an invitation" do
    invitation = create_invitation
    MutedUser.create!(user: sender, muted_user: recipient)
    sign_in(recipient)

    put "/where-is-my-friends/practice-invitations/#{invitation.id}/accept.json"

    expect(response.status).to eq(422)
    expect(invitation.reload).to be_pending
    expect(Topic.where(archetype: Archetype.private_message)).to be_empty
  end

  it "supports decline and ignore without creating a PM" do
    declined = create_invitation(recipient: recipient)
    ignored = create_invitation(recipient: other_user)

    sign_in(recipient)
    put "/where-is-my-friends/practice-invitations/#{declined.id}/decline.json"
    expect(response.status).to eq(200)
    expect(declined.reload.status).to eq("declined")

    sign_in(other_user)
    put "/where-is-my-friends/practice-invitations/#{ignored.id}/ignore.json"
    expect(response.status).to eq(200)
    expect(ignored.reload.status).to eq("ignored")
    expect(Topic.where(archetype: Archetype.private_message)).to be_empty
  end

  it "lists only invitations involving the current member" do
    incoming = create_invitation(sender: other_user, recipient: sender)
    outgoing = create_invitation(sender: sender, recipient: recipient)
    create_invitation(sender: recipient, recipient: other_user)

    get "/where-is-my-friends/practice-invitations.json"

    expect(response.status).to eq(200)
    expect(response.parsed_body.fetch("incoming").pluck("id")).to eq([incoming.id])
    expect(response.parsed_body.fetch("outgoing").pluck("id")).to eq([outgoing.id])
  end

  it "exposes sender_onboarding_incomplete in availability without leaking recipient state" do
    get "/where-is-my-friends/practice-invitations/availability.json",
        params: {
          username: recipient.username,
        }

    expect(response.status).to eq(200)
    expect(response.parsed_body).to include(
      "available" => true,
      "sender_onboarding_incomplete" => false,
    )

    WhereIsMyFriendsInterestProfile.where(user_id: sender.id).delete_all

    get "/where-is-my-friends/practice-invitations/availability.json",
        params: {
          username: recipient.username,
        }

    expect(response.status).to eq(200)
    expect(response.parsed_body).to include(
      "available" => true,
      "sender_onboarding_incomplete" => true,
    )
  end

  it "marks pending invitation reminders read when the inbox is opened" do
    invitation = create_invitation
    reminder =
      Notification.create!(
        user: recipient,
        notification_type: Notification.types[:custom],
        data: {
          message: "where_is_my_friends.practice_invitations.reminder_notification_message",
          notification_source: "practice_invitation_reminder",
          action_url: "/where-is-my-friends/interests",
          practice_invitation_ids: [invitation.id],
        }.to_json,
      )

    sign_in(recipient)
    get "/where-is-my-friends/practice-invitations.json"

    expect(response.status).to eq(200)
    expect(reminder.reload.read).to eq(true)
  end

  it "keeps the interest label as history after an administrator deletes the tag" do
    post_invitation
    invitation = WhereIsMyFriendsPracticeInvitation.last

    ruby_tag.destroy!
    get "/where-is-my-friends/practice-invitations.json"

    expect(response.status).to eq(200)
    expect(invitation.reload).to have_attributes(tag_id: nil, interest_name: "ruby")
    expect(response.parsed_body.dig("outgoing", 0, "interest")).to eq("id" => nil, "name" => "ruby")
  end

  it "rejects low-trust, opted-out, blocked, invalid-interest, and duplicate invites" do
    sender.change_trust_level!(TrustLevel[0])
    post_invitation
    expect(response.status).to eq(403)

    sender.change_trust_level!(TrustLevel[1])
    recipient.user_option.update!(where_is_my_friends_accept_practice_invitations: false)
    post_invitation
    expect(response.status).to eq(422)

    recipient.user_option.update!(where_is_my_friends_accept_practice_invitations: true)
    MutedUser.create!(user: recipient, muted_user: sender)
    post_invitation
    expect(response.status).to eq(422)
    MutedUser.delete_all

    post_invitation(tag: design_tag)
    expect(response.status).to eq(422)

    post_invitation
    expect(response.status).to eq(200)
    sign_in(recipient)
    post_invitation(recipient: sender)
    expect(response.status).to eq(422)
  end

  it "honors the recipient private-message allowlist before creating an invitation" do
    recipient.user_option.update!(enable_allowed_pm_users: true)

    post_invitation

    expect(response.status).to eq(422)
    expect(WhereIsMyFriendsPracticeInvitation.count).to eq(0)

    AllowedPmUser.create!(user: recipient, allowed_pm_user: sender)
    post_invitation

    expect(response.status).to eq(200)
  end

  it "enforces the configured daily invitation limit" do
    SiteSetting.where_is_my_friends_practice_invitation_daily_limit = 1

    post_invitation(recipient: recipient)
    expect(response.status).to eq(200)
    post_invitation(recipient: other_user)
    expect(response.status).to eq(429)
  end

  it "reports common public interests for the profile entry point" do
    get "/where-is-my-friends/practice-invitations/availability.json",
        params: {
          username: recipient.username,
        }

    expect(response.status).to eq(200)
    expect(response.parsed_body).to include(
      "recipient_id" => recipient.id,
      "username" => recipient.username,
      "interests" => [{ "id" => ruby_tag.id, "name" => "ruby" }],
    )
  end

  it "returns no member details when the profile target is unavailable" do
    recipient.user_option.update!(where_is_my_friends_accept_practice_invitations: false)

    get "/where-is-my-friends/practice-invitations/availability.json",
        params: {
          username: recipient.username,
        }

    expect(response.status).to eq(200)
    expect(response.parsed_body).to include("available" => false, "interests" => [])
  end

  it "reports coarse recipient_low_activity without exposing timestamps" do
    recipient.update_columns(last_seen_at: 45.days.ago)
    get "/where-is-my-friends/practice-invitations/availability.json",
        params: {
          username: recipient.username,
        }
    expect(response.parsed_body["recipient_low_activity"]).to eq(true)
    expect(response.parsed_body).not_to have_key("last_seen_at")

    recipient.user_option.update!(hide_presence: true)
    get "/where-is-my-friends/practice-invitations/availability.json",
        params: {
          username: recipient.username,
        }
    expect(response.parsed_body["recipient_low_activity"]).to eq(false)

    recipient.user_option.update!(hide_presence: false)
    recipient.update_columns(last_seen_at: 2.days.ago)
    get "/where-is-my-friends/practice-invitations/availability.json",
        params: {
          username: recipient.username,
        }
    expect(response.parsed_body["recipient_low_activity"]).to eq(false)
  end

  it "marks only the exact invitation notification as read" do
    invitation = create_invitation
    exact =
      Notification.create!(
        user: recipient,
        notification_type: Notification.types[:custom],
        data: {
          message: "where_is_my_friends.practice_invitations.notification_message",
          practice_invitation_id: invitation.id,
        }.to_json,
      )
    prefix_collision =
      Notification.create!(
        user: recipient,
        notification_type: Notification.types[:custom],
        data: {
          message: "where_is_my_friends.practice_invitations.notification_message",
          practice_invitation_id: "#{invitation.id}0".to_i,
        }.to_json,
      )
    sign_in(recipient)

    put "/where-is-my-friends/practice-invitations/#{invitation.id}/decline.json"

    expect(response.status).to eq(200)
    expect(exact.reload).to be_read
    expect(prefix_collision.reload).not_to be_read
  end

  it "allows TL0 starter invitations without shared interest tags and supports sender cancel" do
    SiteSetting.where_is_my_friends_practice_invitation_min_trust_level = 0
    if SiteSetting.respond_to?(:direct_message_enabled_groups=)
      SiteSetting.direct_message_enabled_groups = Group::AUTO_GROUPS[:trust_level_0].to_s
    end
    SiteSetting.personal_message_enabled_groups = Group::AUTO_GROUPS[:trust_level_0].to_s
    tl0_sender = Fabricate(:user, trust_level: TrustLevel[0], refresh_auto_groups: true)
    recipient.user_option.update!(where_is_my_friends_accept_practice_invitations: true)
    sign_in(tl0_sender)

    get "/where-is-my-friends/practice-invitations/availability.json",
        params: {
          username: recipient.username,
        }

    expect(response.status).to eq(200)
    expect(response.parsed_body.fetch("available")).to eq(true)
    expect(response.parsed_body.fetch("starter_topics")).not_to be_empty

    post "/where-is-my-friends/practice-invitations.json",
         params: {
           recipient_id: recipient.id,
           starter_key: "online_chat",
         }

    expect(response.status).to eq(200)
    invitation_id = response.parsed_body.dig("invitation", "id")
    invitation = WhereIsMyFriendsPracticeInvitation.find(invitation_id)
    expect(invitation.tag_id).to be_nil
    expect(invitation.status).to eq("pending")

    sign_in(recipient)
    put "/where-is-my-friends/practice-invitations/#{invitation.id}/cancel.json"
    expect(response.status).to eq(404)

    sign_in(tl0_sender)
    put "/where-is-my-friends/practice-invitations/#{invitation.id}/cancel.json"
    expect(response.status).to eq(200)
    expect(invitation.reload.status).to eq("cancelled")
  end

  it "rejects unknown starter keys" do
    sign_in(sender)

    post "/where-is-my-friends/practice-invitations.json",
         params: {
           recipient_id: recipient.id,
           starter_key: "not_a_starter",
         }

    expect(response.status).to eq(422)
  end

  it "notifies the sender when an invitation is accepted via PM fallback" do
    SiteSetting.chat_enabled = false if SiteSetting.respond_to?(:chat_enabled=)
    invitation = create_invitation
    sign_in(recipient)

    expect {
      put "/where-is-my-friends/practice-invitations/#{invitation.id}/accept.json"
    }.to change {
      Notification.where(user_id: sender.id, notification_type: Notification.types[:custom]).count
    }.by(1)

    expect(response.status).to eq(200)
    expect(response.parsed_body.dig("invitation", "conversation_url")).to be_present
    notification =
      Notification
        .where(user_id: sender.id, notification_type: Notification.types[:custom])
        .order(id: :desc)
        .first
    expect(JSON.parse(notification.data).fetch("message")).to eq(
      "where_is_my_friends.practice_invitations.accepted_notification_message",
    )
  end

  it "creates a 1-on-1 Chat DM channel on accept when Chat is available, and falls back to PM if sender disabled chat" do
    skip("Chat plugin not loaded") unless defined?(::Chat::CreateDirectMessageChannel)

    SiteSetting.chat_enabled = true
    SiteSetting.direct_message_enabled_groups = Group::AUTO_GROUPS[:trust_level_0].to_s
    SiteSetting.chat_allowed_groups = Group::AUTO_GROUPS[:trust_level_0].to_s
    sender.user_option.update!(chat_enabled: true, allow_private_messages: true)
    recipient.user_option.update!(chat_enabled: true, allow_private_messages: true)

    invitation = create_invitation(safety_items: %w[ssc_consensus pure_practice])
    sign_in(recipient)

    expect {
      put "/where-is-my-friends/practice-invitations/#{invitation.id}/accept.json"
    }.to change { ::Chat::Message.count }.by(1)

    expect(response.status).to eq(200)
    invitation.reload
    expect(invitation.status).to eq("accepted")
    expect(invitation.chat_channel_id).to be_present
    expect(invitation.pm_topic_id).to be_nil
    expect(response.parsed_body.dig("invitation", "conversation_url")).to eq(
      "/chat/c/-/#{invitation.chat_channel_id}",
    )

    last_message =
      ::Chat::Message.where(chat_channel_id: invitation.chat_channel_id).order(id: :desc).first
    expect(last_message.message).to include("SSC")

    notification =
      Notification
        .where(user_id: sender.id, notification_type: Notification.types[:custom])
        .order(id: :desc)
        .first
    expect(JSON.parse(notification.data).fetch("action_url")).to eq(
      "/chat/c/-/#{invitation.chat_channel_id}",
    )

    # Fallback to PM when sender has chat disabled
    sender.user_option.update!(chat_enabled: false)
    fallback_invitation = create_invitation(sender: sender, recipient: other_user)
    other_user.user_option.update!(chat_enabled: true, allow_private_messages: true)
    sign_in(other_user)

    expect {
      put "/where-is-my-friends/practice-invitations/#{fallback_invitation.id}/accept.json"
    }.to change {
      WhereIsMyFriendsEvent.where(event_name: "practice_invitation_pm_fallback").count
    }.by(1)

    expect(response.status).to eq(200)
    expect(fallback_invitation.reload.chat_channel_id).to be_nil
    expect(fallback_invitation.pm_topic_id).to be_present
  end

  it "records completion credentials from both participants and exposes channel status" do
    sender.user_option.update!(allow_private_messages: true)
    recipient.user_option.update!(allow_private_messages: true)
    invitation =
      WhereIsMyFriendsPracticeInvitation.create!(
        sender: sender,
        recipient: recipient,
        tag: ruby_tag,
        interest_name: ruby_tag.name,
        status: "accepted",
        responded_at: 1.hour.ago,
        chat_channel_id: 987_654,
      )

    sign_in(other_user)
    get "/where-is-my-friends/practice-invitations/by-channel.json",
        params: {
          chat_channel_id: 987_654,
        }
    expect(response.status).to eq(200)
    expect(response.parsed_body.fetch("invitation")).to be_nil

    put "/where-is-my-friends/practice-invitations/#{invitation.id}/complete.json"
    expect(response.status).to eq(404)

    sign_in(sender)
    get "/where-is-my-friends/practice-invitations/by-channel.json",
        params: {
          chat_channel_id: 987_654,
        }
    expect(response.status).to eq(200)
    expect(response.parsed_body.dig("invitation", "id")).to eq(invitation.id)
    expect(response.parsed_body.dig("invitation", "completed")).to eq(false)

    expect {
      put "/where-is-my-friends/practice-invitations/#{invitation.id}/complete.json"
    }.to change {
      WhereIsMyFriendsEvent.where(event_name: "practice_invitation_completed").count
    }.by(1).and change {
            Notification.where(
              user_id: recipient.id,
              notification_type: Notification.types[:custom],
            ).count
          }.by(1)

    expect(response.status).to eq(200)
    expect(response.parsed_body.fetch("invitation")).to include(
      "completed" => true,
      "mutually_completed" => false,
      "completed_by_me" => true,
      "completed_by_partner" => false,
    )

    completion_notification =
      Notification
        .where(user_id: recipient.id, notification_type: Notification.types[:custom])
        .order(id: :desc)
        .first
    expect(JSON.parse(completion_notification.data).fetch("message")).to eq(
      "where_is_my_friends.practice_invitations.completed_notification_message",
    )

    # Idempotent repeat call by sender does not notify again
    expect {
      put "/where-is-my-friends/practice-invitations/#{invitation.id}/complete.json"
    }.not_to change { Notification.count }
    expect(response.status).to eq(200)

    sign_in(recipient)
    expect {
      put "/where-is-my-friends/practice-invitations/#{invitation.id}/complete.json"
    }.not_to change {
      Notification.where(user_id: sender.id, notification_type: Notification.types[:custom]).count
    }
    expect(response.status).to eq(200)
    expect(response.parsed_body.fetch("invitation")).to include(
      "completed" => true,
      "mutually_completed" => true,
      "completed_by_me" => true,
      "completed_by_partner" => true,
    )

    pm_topic = Fabricate(:private_message_topic, user: sender)
    pm_invitation =
      WhereIsMyFriendsPracticeInvitation.create!(
        sender: sender,
        recipient: other_user,
        tag: ruby_tag,
        interest_name: ruby_tag.name,
        status: "accepted",
        responded_at: 1.hour.ago,
        pm_topic_id: pm_topic.id,
      )
    sign_in(sender)
    get "/where-is-my-friends/practice-invitations/by-channel.json",
        params: {
          pm_topic_id: pm_topic.id,
        }
    expect(response.status).to eq(200)
    expect(response.parsed_body.dig("invitation", "id")).to eq(pm_invitation.id)

    pending_invitation = create_invitation(sender: sender, recipient: other_user)
    sign_in(sender)
    put "/where-is-my-friends/practice-invitations/#{pending_invitation.id}/complete.json"
    expect(response.status).to eq(422)
  end

  private

  def create_interest_profile(user, tag, public: false)
    profile =
      WhereIsMyFriendsInterestProfile.create!(
        user: user,
        purpose: "connect",
        personalization_enabled: true,
        recommendable: true,
        show_interests_publicly: public,
        completed_at: Time.current,
      )
    profile.interests.create!(tag: tag, position: 0)
    profile
  end

  def create_invitation(sender: self.sender, recipient: self.recipient, safety_items: [])
    WhereIsMyFriendsPracticeInvitation.create!(
      sender: sender,
      recipient: recipient,
      tag: ruby_tag,
      status: "pending",
      safety_items: safety_items,
    )
  end

  def post_invitation(recipient: self.recipient, tag: ruby_tag)
    post "/where-is-my-friends/practice-invitations.json",
         params: {
           recipient_id: recipient.id,
           tag_id: tag.id,
         }
  end
end
