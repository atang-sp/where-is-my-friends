# frozen_string_literal: true

RSpec.describe "User login locale sync" do
  fab!(:user) { Fabricate(:user, locale: "zh_CN") }
  let(:email_token) { Fabricate(:email_token, user: user) }

  def set_user_locales_allowed(enabled)
    if SiteSetting.respond_to?(:allowed_user_locales=)
      SiteSetting.allowed_user_locales = enabled ? "all" : ""
    else
      SiteSetting.allow_user_locale = enabled
    end
  end

  before do
    user.update_columns(locale: "zh_CN")
    user.reload
    EmailToken.confirm(email_token.token)
    SiteSetting.where_is_my_friends_enabled = true
    set_user_locales_allowed(true)
    SiteSetting.set_locale_from_cookie = true
    SiteSetting.set_locale_from_param = true
  end

  describe "POST /session" do
    it "synchronizes user locale from locale cookie on successful login" do
      cookies["locale"] = "en"

      post "/session.json",
           params: {
             login: user.username,
             password: "myawesomepassword",
           }

      expect(response.status).to eq(200)
      expect(user.reload.locale).to eq("en")
    end

    it "synchronizes user locale from URL or body parameter when cookie is absent" do
      post "/session.json",
           params: {
             login: user.username,
             password: "myawesomepassword",
             tl: "ja",
           }

      expect(response.status).to eq(200)
      expect(user.reload.locale).to eq("ja")
    end

    it "does not update user locale if selected locale is unavailable" do
      cookies["locale"] = "invalid_lang"

      post "/session.json",
           params: {
             login: user.username,
             password: "myawesomepassword",
           }

      expect(response.status).to eq(200)
      expect(user.reload.locale).to eq("zh_CN")
    end

    it "does not update user locale when allow_user_locale setting is disabled" do
      set_user_locales_allowed(false)
      cookies["locale"] = "en"

      post "/session.json",
           params: {
             login: user.username,
             password: "myawesomepassword",
           }

      expect(response.status).to eq(200)
      expect(user.reload.locale).to eq("zh_CN")
    end

    it "does not update user locale from cookie when set_locale_from_cookie is disabled" do
      SiteSetting.set_locale_from_cookie = false
      cookies["locale"] = "en"

      post "/session.json",
           params: {
             login: user.username,
             password: "myawesomepassword",
           }

      expect(response.status).to eq(200)
      expect(user.reload.locale).to eq("zh_CN")
    end

    it "respects allowed_user_locales allowlist when syncing guest locale" do
      skip "allowed_user_locales not available on this core" unless SiteSetting.respond_to?(
        :allowed_user_locales=,
      )

      SiteSetting.allowed_user_locales = "zh_CN|ja"
      cookies["locale"] = "en"

      post "/session.json",
           params: {
             login: user.username,
             password: "myawesomepassword",
           }

      expect(response.status).to eq(200)
      expect(user.reload.locale).to eq("zh_CN")

      cookies["locale"] = "ja"

      post "/session.json",
           params: {
             login: user.username,
             password: "myawesomepassword",
           }

      expect(response.status).to eq(200)
      expect(user.reload.locale).to eq("ja")
    end
  end
end
