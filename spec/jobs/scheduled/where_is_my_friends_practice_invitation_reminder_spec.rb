# frozen_string_literal: true

RSpec.describe Jobs::WhereIsMyFriendsPracticeInvitationReminder do
  fab!(:sender, :user)
  fab!(:recipient, :user)
  fab!(:tag)

  subject(:job) { described_class.new }

  before do
    SiteSetting.where_is_my_friends_enabled = true
    SiteSetting.where_is_my_friends_practice_invitations_enabled = true
    SiteSetting.where_is_my_friends_practice_invitation_reminder_hours = 48
    recipient.user_option.update!(
      where_is_my_friends_accept_practice_invitations: true
    )
  end

  def create_invitation(overrides = {})
    created_at = overrides.delete(:created_at) || 3.days.ago

    invitation =
      WhereIsMyFriendsPracticeInvitation.create!(
        {
          sender: sender,
          recipient: recipient,
          tag: tag,
          safety_items: %w[ssc_consensus]
        }.merge(overrides)
      )
    invitation.update_columns(created_at: created_at, updated_at: created_at)
    invitation
  end

  it "sends one generic in-product reminder for a pending invitation older than 48 hours" do
    invitation = create_invitation

    expect { job.execute({}) }.to change { recipient.notifications.count }.by(1)

    data = JSON.parse(recipient.notifications.last.data)
    expect(data).to include(
      "title" =>
        "where_is_my_friends.practice_invitations.reminder_notification_title",
      "message" =>
        "where_is_my_friends.practice_invitations.reminder_notification_message",
      "where_is_my_friends" => true,
      "notification_source" => "practice_invitation_reminder",
      "practice_invitation_ids" => [invitation.id]
    )
    expect(data).not_to include(
      "display_username",
      "username",
      "user_id",
      "user_avatar_template"
    )
    expect(data["topic_title"]).to eq(
      I18n.t(
        "where_is_my_friends.practice_invitations.reminder_notification_topic_title",
        count: 1,
        locale: recipient.effective_locale
      )
    )
    expect(data["topic_title"]).not_to include(tag.name)
    expect(data["topic_title"]).not_to include(sender.username)
    expect(invitation.reload.reminder_sent_at).to be_present
  end

  it "does not remind before the configured delay" do
    create_invitation(created_at: 47.hours.ago)

    expect { job.execute({}) }.not_to change { recipient.notifications.count }
  end

  it "does not remind invitations older than the maximum reminder age" do
    create_invitation(
      created_at:
        WhereIsMyFriendsPracticeInvitation::REMINDER_MAX_AGE.ago - 1.hour
    )

    expect { job.execute({}) }.not_to change { recipient.notifications.count }
  end

  it "does not remind invitations that are no longer pending" do
    %w[accepted declined ignored cancelled].each do |status|
      create_invitation(status: status)
    end

    expect { job.execute({}) }.not_to change { recipient.notifications.count }
  end

  it "does not remind legacy reconfirmed records" do
    create_invitation(source: "legacy_reconfirmed")

    expect { job.execute({}) }.not_to change { recipient.notifications.count }
  end

  it "does not remind when the recipient opted out" do
    recipient.user_option.update!(
      where_is_my_friends_accept_practice_invitations: false
    )
    create_invitation

    expect { job.execute({}) }.not_to change { recipient.notifications.count }
  end

  it "does not remind when either participant muted or ignored the other" do
    create_invitation
    MutedUser.create!(user: recipient, muted_user: sender)

    expect { job.execute({}) }.not_to change { recipient.notifications.count }

    MutedUser.delete_all
    IgnoredUser.create!(
      user: sender,
      ignored_user: recipient,
      expiring_at: 1.year.from_now
    )

    expect { job.execute({}) }.not_to change { recipient.notifications.count }
  end

  it "is idempotent" do
    create_invitation
    job.execute({})

    expect { job.execute({}) }.not_to change { recipient.notifications.count }
  end

  it "batches multiple pending invitations into one reminder" do
    first = create_invitation
    other_sender = Fabricate(:user)
    second = create_invitation(sender: other_sender)

    expect { job.execute({}) }.to change { recipient.notifications.count }.by(1)

    data = JSON.parse(recipient.notifications.last.data)
    expect(data["practice_invitation_ids"]).to contain_exactly(
      first.id,
      second.id
    )
    expect(first.reload.reminder_sent_at).to be_present
    expect(second.reload.reminder_sent_at).to be_present
  end

  it "records an analytics event without invitation identifiers" do
    create_invitation

    expect do job.execute({}) end.to change {
      WhereIsMyFriendsEvent.where(
        event_name: "practice_invitation_reminder_sent"
      ).count
    }.by(1)

    event =
      WhereIsMyFriendsEvent.where(
        event_name: "practice_invitation_reminder_sent"
      ).last
    expect(event.user_id).to eq(recipient.id)
  end

  it "does nothing when the reminder delay is disabled" do
    SiteSetting.where_is_my_friends_practice_invitation_reminder_hours = 0
    create_invitation

    expect { job.execute({}) }.not_to change { recipient.notifications.count }
  end

  it "sends a privacy-safe reminder email when enabled and opted in" do
    SiteSetting.where_is_my_friends_practice_invitation_reminder_email_enabled =
      true
    SiteSetting.disable_emails = "no"
    recipient.user_option.update!(
      where_is_my_friends_email_practice_invitation_reminders: true,
      email_level: UserOption.email_level_types[:always]
    )
    create_invitation(note: "Private note must not leak")

    expect { job.execute({}) }.to change { ActionMailer::Base.deliveries.size }
      .by(1)

    mail = ActionMailer::Base.deliveries.last
    body = mail.body.to_s
    expect(mail.to).to eq([recipient.email])
    expect(body).to include("/where-is-my-friends/interests")
    expect(body).not_to include(sender.username)
    expect(body).not_to include(tag.name)
    expect(body).not_to include("Private note must not leak")
  end

  it "skips reminder email when disabled by user preference or site setting" do
    SiteSetting.where_is_my_friends_practice_invitation_reminder_email_enabled =
      true
    SiteSetting.disable_emails = "no"
    recipient.user_option.update!(
      where_is_my_friends_email_practice_invitation_reminders: false
    )
    create_invitation

    expect { job.execute({}) }.not_to change {
      ActionMailer::Base.deliveries.size
    }

    recipient.user_option.update!(
      where_is_my_friends_email_practice_invitation_reminders: true,
      email_level: UserOption.email_level_types[:never]
    )
    create_invitation(sender: Fabricate(:user))

    expect { job.execute({}) }.not_to change {
      ActionMailer::Base.deliveries.size
    }

    recipient.user_option.update!(
      email_level: UserOption.email_level_types[:always]
    )
    SiteSetting.disable_emails = "yes"
    create_invitation(sender: Fabricate(:user))

    expect { job.execute({}) }.not_to change {
      ActionMailer::Base.deliveries.size
    }
  end
end
