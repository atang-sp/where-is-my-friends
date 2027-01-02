# frozen_string_literal: true

module WhereIsMyFriends
  module LikePushNotifications
    SUPPORTED_TYPE_NAMES = %i[liked liked_consolidated reaction].freeze

    def self.supported_notification_types
      SUPPORTED_TYPE_NAMES.filter_map { |name| Notification.types[name] }
    end

    def self.handle(notification)
      return false unless enabled?
      return false if notification.blank? || notification.read?
      unless supported_notification_types.include?(
               notification.notification_type
             )
        return false
      end

      user = notification.user
      return false unless eligible_user?(user)

      data = notification.data_hash || {}
      return false if reaction_refresh?(notification, data)

      post = resolve_post(notification, data)
      return false if post.blank? || post.trashed?
      return false if post.topic.blank? || post.topic.trashed?
      return false unless user.guardian.can_see?(post)

      actor_username = extract_actor_username(data)
      return false if actor_username.blank?
      return false if actor_username.casecmp?(user.username)

      PostAlerter.create_notification_alert(
        user: user,
        post: post,
        notification_type: notification.notification_type,
        username: actor_username
      )
      true
    rescue StandardError => e
      Rails.logger.warn(
        "WhereIsMyFriends::LikePushNotifications failed: #{e.class}: #{e.message}"
      )
      false
    end

    def self.enabled?
      SiteSetting.where_is_my_friends_enabled &&
        SiteSetting.where_is_my_friends_like_push_notifications_enabled
    end
    private_class_method :enabled?

    def self.eligible_user?(user)
      return false if user.blank? || !user.active? || user.bot?
      return false if user.suspended? || user.do_not_disturb?

      user.user_option&.like_notification_frequency !=
        UserOption.like_notification_frequency_type[:never]
    end
    private_class_method :eligible_user?

    def self.reaction_refresh?(notification, data)
      reaction_type = Notification.types[:reaction]
      reaction_type.present? &&
        notification.notification_type == reaction_type &&
        data[:original_post_id].blank?
    end
    private_class_method :reaction_refresh?

    def self.resolve_post(notification, data)
      if data[:original_post_id].present?
        post = Post.find_by(id: data[:original_post_id])
        return post if post.present?
      end

      if notification.topic_id.present? && notification.post_number.present?
        Post.find_by(
          topic_id: notification.topic_id,
          post_number: notification.post_number
        )
      end
    end
    private_class_method :resolve_post

    def self.extract_actor_username(data)
      data[:display_username].presence || data[:original_username].presence ||
        data[:username].presence
    end
    private_class_method :extract_actor_username
  end
end
