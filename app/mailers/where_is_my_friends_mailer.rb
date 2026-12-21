# frozen_string_literal: true

class WhereIsMyFriendsMailer < ::ActionMailer::Base
  include Email::BuildEmailHelper

  def practice_invitation_reminder(user, count:)
    I18n.with_locale(user.effective_locale) do
      inbox_url = "#{Discourse.base_url}/where-is-my-friends/interests"
      prefs_url =
        "#{Discourse.base_url}/u/#{user.encoded_username}/preferences/notifications"
      build_email(
        user.email,
        subject:
          I18n.t(
            "where_is_my_friends.practice_invitations.reminder_email_subject",
            site_name: SiteSetting.title,
          ),
        body:
          I18n.t(
            "where_is_my_friends.practice_invitations.reminder_email_body",
            count: count,
            inbox_url: inbox_url,
            preferences_url: prefs_url,
            site_name: SiteSetting.title,
          ),
      )
    end
  end
end
