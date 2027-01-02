# frozen_string_literal: true

# name: where-is-my-friends
# about: Interest-based community introductions and city-first local member discovery
# version: 1.39.0
# authors: atang
# url: https://github.com/atang-sp/where-is-my-friends
# required_version: 2026.7.0-latest

enabled_site_setting :where_is_my_friends_enabled
add_admin_route(
  "where_is_my_friends.admin.ai_providers.title",
  "where-is-my-friends",
  { use_new_show_route: true }
)

register_asset "stylesheets/where-is-my-friends.scss"
register_asset "stylesheets/avatar-frames.scss"
register_asset "stylesheets/published-page-serial.scss"
register_asset "stylesheets/custom-emoji-size.scss"
register_svg_icon "plug"
register_svg_icon "floppy-disk"
register_svg_icon "plane"
register_svg_icon "tag"
register_svg_icon "globe"
register_svg_icon "circle-check"

require_relative "lib/where_is_my_friends/engine"
require_relative "lib/where_is_my_friends/published_page_serial"
require_relative "lib/where_is_my_friends/published_page_metrics"
require_relative "lib/where_is_my_friends/like_push_notifications"

after_initialize do
  SiteSetting.set_locale_from_accept_language_header = true
  if SiteSetting.respond_to?(:allowed_user_locales=)
    SiteSetting.allowed_user_locales = "all" if SiteSetting.allowed_user_locales.blank?
  elsif SiteSetting.respond_to?(:allow_user_locale=)
    SiteSetting.allow_user_locale = true
  end
  SiteSetting.set_locale_from_cookie = true
  SiteSetting.set_locale_from_param = true

  if Discourse.respond_to?(:anonymous_locale)
    module AnonymousLocaleSupport
      def anonymous_locale(request)
        locale = super
        return locale if locale.present?

        if SiteSetting.set_locale_from_param
          param_val =
            request.params["tl"] || request.params["locale"] ||
              request.params["lang"]
          return HttpLanguageParser.parse(param_val) if param_val.present?
        end

        if SiteSetting.set_locale_from_cookie
          cookie_val = request.cookies["locale"]
          return HttpLanguageParser.parse(cookie_val) if cookie_val.present?
        end

        nil
      end
    end

    Discourse.singleton_class.prepend(AnonymousLocaleSupport)
  end

  module UserLoginLocaleSync
    def log_on_user(user, *args, **kwargs)
      sync_user_locale_from_guest_selection(user)
      super
    end

    private

    def user_locale_allowed?(target_locale = nil)
      if SiteSetting.respond_to?(:allowed_user_locales)
        allowed = SiteSetting.allowed_user_locales.to_s.strip
        return false if allowed.blank?
        return true if target_locale.nil? || allowed == "all"

        allowed.split("|").include?(target_locale.to_s)
      elsif SiteSetting.respond_to?(:allow_user_locale)
        SiteSetting.allow_user_locale
      else
        false
      end
    end

    def sync_user_locale_from_guest_selection(user)
      return if user.blank? || !user_locale_allowed?

      cookie_val = nil
      if SiteSetting.set_locale_from_cookie
        if respond_to?(:cookies, true)
          cookie_val =
            begin
              cookies["locale"] || cookies[:locale]
            rescue StandardError
              nil
            end
        end
        if cookie_val.blank? && respond_to?(:request) &&
             request.respond_to?(:cookies)
          cookie_val =
            begin
              request.cookies["locale"] || request.cookies[:locale]
            rescue StandardError
              nil
            end
        end
      end

      param_val = nil
      if SiteSetting.set_locale_from_param
        if respond_to?(:params, true)
          param_val =
            begin
              params["locale"] || params[:locale] || params["tl"] ||
                params[:tl] || params["lang"] || params[:lang]
            rescue StandardError
              nil
            end
        end
        if param_val.blank? && respond_to?(:request) &&
             request.respond_to?(:params)
          param_val =
            begin
              request.params["locale"] || request.params[:locale] ||
                request.params["tl"] || request.params[:tl] ||
                request.params["lang"] || request.params[:lang]
            rescue StandardError
              nil
            end
        end
      end

      guest_locale = cookie_val.presence || param_val.presence
      return if guest_locale.blank?

      require "http_accept_language" unless defined?(HttpAcceptLanguage)
      available_locales =
        I18n.available_locales.map { |locale| locale.to_s.tr("_", "-") }
      parser = HttpAcceptLanguage::Parser.new(guest_locale.to_s.tr("_", "-"))
      target_locale =
        parser.language_region_compatible_from(available_locales)&.tr("-", "_")

      return if target_locale.blank?
      return unless I18n.locale_available?(target_locale)
      return unless user_locale_allowed?(target_locale)
      return if user.locale == target_locale

      user.update_column(:locale, target_locale)
      user.locale = target_locale
    rescue => e
      Rails.logger.warn("Failed to sync user locale on login: #{e.message}")
    end
  end

  if CurrentUser.ancestors.exclude?(UserLoginLocaleSync)
    CurrentUser.prepend(UserLoginLocaleSync)
  end

  published_pages_view_path = File.expand_path("app/views", __dir__)
  reloadable_patch do
    if PublishedPagesController.view_paths.first.to_s !=
         published_pages_view_path
      PublishedPagesController.prepend_view_path(published_pages_view_path)
    end

    if TopicsController.ancestors.exclude?(
         WhereIsMyFriends::PublishedPageCtaTracker
       )
      TopicsController.prepend(WhereIsMyFriends::PublishedPageCtaTracker)
      TopicsController.prepend_before_action(
        :track_where_is_my_friends_published_page_cta,
        only: [:show]
      )
    end
  end

  SeedFu.fixture_paths << Rails
    .root
    .join("plugins/where-is-my-friends/db/fixtures")
    .to_s

  Rails.application.config.filter_parameters |= %i[
    api_key
    token
    claim_token
    latitude
    longitude
    location_accuracy
  ]

  require_relative "lib/where_is_my_friends/avatar_frame_helper"
  require_relative "lib/where_is_my_friends/interest_visibility"
  require_relative "lib/where_is_my_friends/flying_chess"
  require_relative "lib/where_is_my_friends/flying_chess/claim_token"
  if PostRevisor.ancestors.exclude?(WhereIsMyFriends::DynamicPostRevisor)
    PostRevisor.prepend(WhereIsMyFriends::DynamicPostRevisor)
  end
  if PostValidator.ancestors.exclude?(WhereIsMyFriends::DynamicPostValidator)
    PostValidator.prepend(WhereIsMyFriends::DynamicPostValidator)
  end

  register_topic_custom_field_type(
    "where_is_my_friends_licensed_import_source_id",
    :integer
  )
  register_topic_custom_field_type(
    "where_is_my_friends_licensed_import_source_key",
    :string
  )
  register_topic_custom_field_type(
    WhereIsMyFriends::DynamicFeed::FIELD,
    :boolean
  )
  allow_new_queued_post_payload_attribute(
    WhereIsMyFriends::DynamicFeed::INTERNAL_CREATION_PARAM
  )

  on(:after_validate_topic) do |topic, _creator|
    dynamic_category_id =
      SiteSetting.where_is_my_friends_dynamics_category_id.to_i
    next if dynamic_category_id.zero?
    next unless topic.category_id == dynamic_category_id
    next if WhereIsMyFriends::DynamicFeed.creating?

    topic.errors.add(:base, I18n.t("where_is_my_friends.dynamics.unavailable"))
  end

  on(:before_create_topic) do |topic, creator|
    unless creator.opts[WhereIsMyFriends::DynamicFeed::INTERNAL_CREATION_PARAM]
      next
    end

    topic.custom_fields[WhereIsMyFriends::DynamicFeed::FIELD] = true
  end

  on(:before_create_post) do |post, _options|
    creating_dynamic = WhereIsMyFriends::DynamicFeed.creating?
    existing_dynamic =
      post.topic_id.present? &&
        WhereIsMyFriends::DynamicFeed.dynamic?(post.topic)
    next unless creating_dynamic || existing_dynamic

    post.cooking_options =
      WhereIsMyFriends::DynamicFeed.plain_link_cooking_options(
        post.cooking_options
      )
  end

  validate(:post, :validate_where_is_my_friends_dynamic_content) do
    next unless raw_changed?

    creating_dynamic = WhereIsMyFriends::DynamicFeed.creating?
    existing_dynamic =
      topic_id.present? && WhereIsMyFriends::DynamicFeed.dynamic?(topic)
    next unless creating_dynamic || existing_dynamic

    message =
      WhereIsMyFriends::DynamicFeed.validation_message(
        raw,
        enforce_length: creating_dynamic || post_number == 1
      )
    errors.add(:raw, message) if message
  end

  on(:before_post_process_cooked) do |document, post|
    next unless WhereIsMyFriends::DynamicFeed.dynamic?(post.topic)

    WhereIsMyFriends::DynamicFeed.disable_oneboxes!(document)
  end

  on(:post_edited) do |post|
    next unless post.is_first_post?
    next unless WhereIsMyFriends::DynamicFeed.dynamic?(post.topic)

    editor = User.find_by(id: post.last_editor_id)
    attributes = {}
    if post.previous_changes.key?("raw") || !editor&.staff?
      attributes[:title] = WhereIsMyFriends::DynamicFeed.title_for(post.raw)
    end
    post.topic.update!(attributes) if attributes.present?
    post.topic.tags.delete_all if post.topic.tags.exists?
  end

  on(:topic_tags_changed) do |topic, _payload|
    next unless WhereIsMyFriends::DynamicFeed.dynamic?(topic)

    topic.tags.delete_all
  end

  TopicQuery.add_custom_filter(
    :where_is_my_friends_without_dynamics
  ) do |result|
    result.where.not(
      id:
        TopicCustomField.where(
          name: WhereIsMyFriends::DynamicFeed::FIELD
        ).select(:topic_id)
    )
  end

  if TopicTrackingState.singleton_class.ancestors.exclude?(
       WhereIsMyFriends::DynamicTopicTrackingState
     )
    TopicTrackingState.singleton_class.prepend(
      WhereIsMyFriends::DynamicTopicTrackingState
    )
  end

  UserUpdater::OPTION_ATTR.push(:where_is_my_friends_notify_city)
  UserUpdater::OPTION_ATTR.push(:where_is_my_friends_notify_nearby)
  UserUpdater::OPTION_ATTR.push(
    :where_is_my_friends_accept_practice_invitations
  )
  UserUpdater::OPTION_ATTR.push(
    :where_is_my_friends_email_practice_invitation_reminders
  )
  add_to_serializer(:user_option, :where_is_my_friends_notify_city) do
    object.where_is_my_friends_notify_city
  end
  add_to_serializer(:user_option, :where_is_my_friends_notify_nearby) do
    object.where_is_my_friends_notify_nearby
  end
  add_to_serializer(
    :user_option,
    :where_is_my_friends_accept_practice_invitations
  ) { object.where_is_my_friends_accept_practice_invitations }
  add_to_serializer(
    :user_option,
    :where_is_my_friends_email_practice_invitation_reminders
  ) { object.where_is_my_friends_email_practice_invitation_reminders }
  UserUpdater::OPTION_ATTR.push(:where_is_my_friends_accept_user_tags)
  add_to_serializer(:user_option, :where_is_my_friends_accept_user_tags) do
    object.where_is_my_friends_accept_user_tags
  end

  add_to_serializer(:user_card, :where_is_my_friends_city) do
    UserLocation.discoverable.find_by(user_id: object.id)&.city
  end

  add_to_serializer(:user, :where_is_my_friends_city) do
    UserLocation.discoverable.find_by(user_id: object.id)&.city
  end

  add_to_serializer(:user, :where_is_my_friends_flying_chess) do
    if WhereIsMyFriends::FlyingChess.achievements_enabled?
      profile = WhereIsMyFriendsFlyingChessProfile.find_by(user: object)
      if profile&.visible_to?(scope.user)
        WhereIsMyFriendsFlyingChessProfileSerializer.new(
          profile,
          scope: scope,
          root: false
        ).as_json
      end
    end
  end

  add_to_serializer(
    :current_user,
    :where_is_my_friends_interest_onboarding_state
  ) { WhereIsMyFriends::InterestVisibility.onboarding_state(object) }

  add_to_serializer(:user_card, :where_is_my_friends_public_interests) do
    WhereIsMyFriends::InterestVisibility.public_interests(
      object,
      guardian: scope
    )
  end

  add_to_serializer(
    :user_card,
    :where_is_my_friends_practice_invitation_interests
  ) do
    if scope.user
      WhereIsMyFriends::CurrentContext
        .invitation_eligibility(sender: scope.user, recipient: object)
        .public_common_interests
        .map { |tag| { id: tag.id, name: tag.name } }
    else
      []
    end
  end

  add_to_serializer(:user_card, :where_is_my_friends_can_invite) do
    if scope.user
      WhereIsMyFriends::CurrentContext
        .invitation_eligibility(sender: scope.user, recipient: object)
        .can_invite?
    else
      false
    end
  end

  add_to_serializer(:user, :where_is_my_friends_can_invite) do
    if scope.user
      WhereIsMyFriends::CurrentContext
        .invitation_eligibility(sender: scope.user, recipient: object)
        .can_invite?
    else
      false
    end
  end

  add_to_serializer(:user, :where_is_my_friends_public_interests) do
    WhereIsMyFriends::InterestVisibility.public_interests(
      object,
      guardian: scope
    )
  end

  add_to_serializer(:topic_view, :where_is_my_friends_dynamic) do
    WhereIsMyFriends::DynamicFeed.dynamic?(object.topic)
  end

  add_to_serializer(
    :user,
    :where_is_my_friends_practice_invitation_interests
  ) do
    if scope.user
      WhereIsMyFriends::CurrentContext
        .invitation_eligibility(sender: scope.user, recipient: object)
        .public_common_interests
        .map { |tag| { id: tag.id, name: tag.name } }
    else
      []
    end
  end

  add_to_serializer(:user_card, :where_is_my_friends_user_tags) do
    if scope.user && WhereIsMyFriends::UserTagVisibility.feature_enabled?
      WhereIsMyFriends::UserTagVisibility.public_tags_for(
        object,
        viewer: scope.user
      )
    else
      []
    end
  end

  add_to_serializer(:user, :where_is_my_friends_user_tags) do
    if scope.user && WhereIsMyFriends::UserTagVisibility.feature_enabled?
      WhereIsMyFriends::UserTagVisibility.public_tags_for(
        object,
        viewer: scope.user
      )
    else
      []
    end
  end

  # Preload community levels and role badges in bulk for topic lists and topic views
  if TopicList.respond_to?(:on_preload)
    TopicList.on_preload do |topics, topic_list|
      user_ids =
        Array(topics).flat_map do |topic|
          poster_ids =
            Array(topic.try(:posters)).filter_map do |poster|
              poster.try(:user_id) || poster.try(:user)&.id
            end
          [
            topic.user_id,
            topic.last_post_user_id,
            *Array(topic.try(:featured_user_ids)),
            *poster_ids,
          ]
        end
      user_ids << topic_list.current_user.id if topic_list&.current_user
      WhereIsMyFriends::AvatarFrameHelper.preload_for_user_ids(user_ids)
    end
  end

  if TopicView.respond_to?(:on_preload)
    TopicView.on_preload do |topic_view|
      posts = Array(topic_view.try(:posts))
      user_ids = [
        topic_view.try(:user)&.id,
        topic_view.try(:topic)&.user_id,
        topic_view.try(:topic)&.last_post_user_id,
        *posts.map(&:user_id),
        *posts.map(&:last_editor_id),
      ]
      WhereIsMyFriends::AvatarFrameHelper.preload_for_user_ids(user_ids)
    end
  end

  # Enrich basic user representations so all topic posters, header current_user, etc. receive community_level
  %i[basic_user current_user poster].each do |serializer|
    add_to_serializer(serializer, :community_level) do
      user_obj = respond_to?(:user) ? user : object
      WhereIsMyFriends::AvatarFrameHelper.community_level_for(user_obj)
    end
  end

  # Enrich user representations and posts with role_key for micro badges (主 / 被 / 双)
  %i[basic_user current_user poster user_card user].each do |serializer|
    add_to_serializer(serializer, :role_key) do
      user_obj = respond_to?(:user) ? user : object
      WhereIsMyFriends::AvatarFrameHelper.role_key_for(user_obj)
    end
  end

  add_to_serializer(:post, :role_key) do
    WhereIsMyFriends::AvatarFrameHelper.role_key_for(object.user)
  end

  on(:user_destroyed) do |user|
    WhereIsMyFriendsFlyingChessCompletion.where(user_id: user.id).delete_all
    WhereIsMyFriendsFlyingChessProfile.where(user_id: user.id).delete_all
  end

  on_enabled_change do |old_value, new_value|
    next if old_value == new_value

    Jobs.enqueue(Jobs::WhereIsMyFriendsSynchronizeFlyingChessBadges)
  end

  on(:site_setting_changed) do |name, old_value, new_value|
    next if old_value == new_value
    if name.to_sym != :where_is_my_friends_flying_chess_achievements_enabled
      next
    end

    Jobs.enqueue(Jobs::WhereIsMyFriendsSynchronizeFlyingChessBadges)
  end

  on(:where_is_my_friends_location_saved) do |user|
    badge = Badge.find_by(name: "Local Explorer")
    BadgeGranter.grant(badge, user) if badge&.enabled
  end

  on(:post_created) do |post|
    next unless WhereIsMyFriends::LocalTopics.local_topic?(post.topic)

    WhereIsMyFriendsEvent.create!(
      user_id: post.user_id,
      event_name: "local_topic_interacted"
    )
  rescue ActiveRecord::RecordInvalid
    # Analytics must never block posting.
  end

  on(:notification_created) do |notification|
    WhereIsMyFriends::LikePushNotifications.handle(notification)
  end

  # Render the Discourse application for the client route, then mount the JSON API.
  Discourse::Application.routes.append do
    unless Discourse.plugins_by_name["discourse-plugin-matching"]
      get "/practice-matching",
          to: redirect("/where-is-my-friends/interests", status: 302)
    end

    get "/where-is-my-friends.json" => "where_is_my_friends/locations#index",
        :as => "where_is_my_friends_data"
    get "/where-is-my-friends" => "list#latest",
        :constraints => ->(request) { request.format.html? }
    get "/where-is-my-friends/interests" => "list#latest",
        :constraints => ->(request) { request.format.html? }
    get "/where-is-my-friends/dynamics" => "list#latest",
        :constraints => ->(request) { request.format.html? }
    get "/where-is-my-friends/tags" => "list#latest",
        :constraints => ->(request) { request.format.html? }
    get "/where-is-my-friends/flying-chess" => "list#latest",
        :constraints => ->(request) { request.format.html? }
    get "/admin/plugins/where-is-my-friends/growth" => "admin/plugins#show",
        :defaults => {
          plugin_id: "where-is-my-friends"
        },
        :constraints => AdminConstraint.new
    get "/admin/plugins/where-is-my-friends/ai-providers" =>
          "admin/plugins#show",
        :defaults => {
          plugin_id: "where-is-my-friends"
        },
        :constraints => AdminConstraint.new
    mount ::WhereIsMyFriends::Engine,
          at: "/where-is-my-friends",
          as: "where_is_my_friends_engine"
  end
end
