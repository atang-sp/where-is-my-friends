import { module, test } from "qunit";
import {
  LARGE_CUSTOM_EMOJIS_CLASS,
  syncLargeCustomEmojisClass,
} from "discourse/plugins/where-is-my-friends/discourse/initializers/custom-emoji-size";

module("Unit | where-is-my-friends | custom emoji size", function () {
  test("toggles the root class based on plugin and emoji settings", function (assert) {
    const root = document.createElement("div");

    assert.true(
      syncLargeCustomEmojisClass(
        {
          where_is_my_friends_enabled: true,
          where_is_my_friends_large_custom_emojis_enabled: true,
        },
        root
      )
    );
    assert.true(root.classList.contains(LARGE_CUSTOM_EMOJIS_CLASS));

    assert.false(
      syncLargeCustomEmojisClass(
        {
          where_is_my_friends_enabled: true,
          where_is_my_friends_large_custom_emojis_enabled: false,
        },
        root
      )
    );
    assert.false(root.classList.contains(LARGE_CUSTOM_EMOJIS_CLASS));

    assert.true(
      syncLargeCustomEmojisClass(
        {
          where_is_my_friends_enabled: true,
          where_is_my_friends_large_custom_emojis_enabled: true,
        },
        root
      )
    );
    assert.true(root.classList.contains(LARGE_CUSTOM_EMOJIS_CLASS));

    assert.false(
      syncLargeCustomEmojisClass(
        {
          where_is_my_friends_enabled: false,
          where_is_my_friends_large_custom_emojis_enabled: true,
        },
        root
      )
    );
    assert.false(root.classList.contains(LARGE_CUSTOM_EMOJIS_CLASS));
  });
});
