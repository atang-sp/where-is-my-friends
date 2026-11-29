import { module, test } from "qunit";
import customActionNotificationRenderer from "discourse/plugins/where-is-my-friends/discourse/lib/custom-action-notification-renderer";

module("Unit | Local Friends custom action notification renderer", function () {
  class NotificationTypeBase {
    constructor(notification) {
      this.notification = notification;
    }

    get linkHref() {
      return "/core-link";
    }
  }

  const Renderer = customActionNotificationRenderer(NotificationTypeBase);

  test("uses a custom action URL when one is present", function (assert) {
    const renderer = new Renderer({
      data: {
        action_url: "/where-is-my-friends/interests",
        message:
          "where_is_my_friends.practice_invitations.notification_message",
      },
    });

    assert.strictEqual(renderer.linkHref, "/where-is-my-friends/interests");
  });

  test("opens a dynamic for lightweight response notifications", function (assert) {
    const renderer = new Renderer({
      data: {
        message: "where_is_my_friends.dynamics.reaction_notifications.curious",
        action_url: "/t/a-dynamic/42",
      },
    });

    assert.strictEqual(renderer.linkHref, "/t/a-dynamic/42");
  });

  test("opens the conversation for accepted invitation notifications", function (assert) {
    const renderer = new Renderer({
      data: {
        message:
          "where_is_my_friends.practice_invitations.accepted_notification_message",
        action_url: "/chat/c/-/77",
      },
    });

    assert.strictEqual(renderer.linkHref, "/chat/c/-/77");
  });

  test("keeps the legacy matching action URL during the overlap release", function (assert) {
    const renderer = new Renderer({
      data: {
        action_url: "/practice-matching",
        message: "practice_matching.notification.mutual_match",
      },
    });

    assert.strictEqual(renderer.linkHref, "/practice-matching");
  });

  test("opens Local Friends for regional digest notifications", function (assert) {
    const renderer = new Renderer({
      data: {
        message: "where_is_my_friends.notification.nearby_weekly",
        where_is_my_friends: true,
        notification_source: "nearby_weekly",
      },
    });

    assert.strictEqual(
      renderer.linkHref,
      "/where-is-my-friends?notification=nearby_weekly"
    );
  });

  test("preserves core link behavior for unrelated custom notifications", function (assert) {
    const renderer = new Renderer({
      data: {
        action_url: "/another-plugin",
        message: "another.plugin.notification",
      },
    });

    assert.strictEqual(renderer.linkHref, "/core-link");
  });
});
