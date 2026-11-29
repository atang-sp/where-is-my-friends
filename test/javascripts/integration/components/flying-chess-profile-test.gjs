import { tracked } from "@glimmer/tracking";
import { render, settled } from "@ember/test-helpers";
import { module, test } from "qunit";
import { setupRenderingTest } from "discourse/tests/helpers/component-test";
import UserTagChips from "discourse/plugins/where-is-my-friends/discourse/components/user-tag-chips";
import FlyingChessProfile from "discourse/plugins/where-is-my-friends/discourse/connectors/user-profile-primary/flying-chess-profile";

module(
  "Integration | Component | flying-chess-profile & user-tag-chips",
  function (hooks) {
    setupRenderingTest(hooks);

    test("FlyingChessProfile shouldRender shows own profile even without completions", async function (assert) {
      const siteSettings = this.owner.lookup("service:site-settings");
      siteSettings.where_is_my_friends_enabled = true;
      siteSettings.where_is_my_friends_flying_chess_achievements_enabled = true;
      siteSettings.where_is_my_friends_flying_chess_game_url =
        "https://example.test/flying-chess";

      assert.true(
        FlyingChessProfile.shouldRender(
          {
            model: {
              username: "alice",
              where_is_my_friends_flying_chess: null,
            },
          },
          { currentUser: { username: "Alice" }, siteSettings }
        )
      );
      assert.false(
        FlyingChessProfile.shouldRender(
          {
            model: { username: "bob", where_is_my_friends_flying_chess: null },
          },
          { currentUser: { username: "Alice" }, siteSettings }
        )
      );

      const outletArgs = {
        model: { username: "alice", where_is_my_friends_flying_chess: null },
      };
      await render(
        <template><FlyingChessProfile @outletArgs={{outletArgs}} /></template>
      );

      assert.dom("[data-test-flying-chess-profile]").exists();
      assert
        .dom("[data-test-start-flying-chess]")
        .hasAttribute("href", "https://example.test/flying-chess");
    });

    test("UserTagChips updates reactively when @tags changes", async function (assert) {
      const siteSettings = this.owner.lookup("service:site-settings");
      siteSettings.where_is_my_friends_enabled = true;
      siteSettings.where_is_my_friends_user_tags_enabled = true;

      class State {
        @tracked tags = [{ id: 1, label: "Reliable", endorser_count: 2 }];
      }
      const state = new State();

      await render(
        <template>
          <UserTagChips @username="bob" @tags={{state.tags}} />
        </template>
      );

      assert.dom("[data-test-user-tag='Reliable']").exists();

      state.tags = [{ id: 2, label: "Warm", endorser_count: 1 }];
      await settled();

      assert.dom("[data-test-user-tag='Reliable']").doesNotExist();
      assert.dom("[data-test-user-tag='Warm']").exists();
    });
  }
);
