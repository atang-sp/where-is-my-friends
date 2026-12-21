import Service from "@ember/service";
import { click, render, settled } from "@ember/test-helpers";
import { module, test } from "qunit";
import { setupRenderingTest } from "discourse/tests/helpers/component-test";
import pretender, { response } from "discourse/tests/helpers/create-pretender";
import UserTagProposeDialog from "discourse/plugins/where-is-my-friends/discourse/components/user-tag-propose-dialog";
import PracticeCompletionButton from "discourse/plugins/where-is-my-friends/discourse/connectors/chat-composer-inline-buttons/practice-completion-button";
import PracticeCompletionTopicButton from "discourse/plugins/where-is-my-friends/discourse/connectors/topic-footer-main-buttons-before-create/practice-completion-topic-button";

class DialogStub extends Service {
  message = null;

  yesNoConfirm(options) {
    this.message = options.message;
    options.didConfirm?.();
    return Promise.resolve(true);
  }
}

class ModalStub extends Service {
  shownComponent = null;
  shownOptions = null;

  show(component, options) {
    this.shownComponent = component;
    this.shownOptions = options;
  }
}

module(
  "Integration | Component | practice-completion-button",
  function (hooks) {
    setupRenderingTest(hooks);

    hooks.beforeEach(function () {
      this.owner.register("service:dialog", DialogStub);
    });

    test("loads channel invitation and records completion credential", async function (assert) {
      let completedPut = false;
      pretender.get(
        "/where-is-my-friends/practice-invitations/by-channel.json",
        () =>
          response({
            invitation: {
              id: 77,
              status: "accepted",
              completed_by_me: false,
              mutually_completed: false,
            },
          })
      );
      pretender.put(
        "/where-is-my-friends/practice-invitations/77/complete.json",
        () => {
          completedPut = true;
          return response({
            invitation: {
              id: 77,
              status: "accepted",
              completed_by_me: true,
              mutually_completed: false,
            },
          });
        }
      );

      const outletArgs = {
        channel: { id: 55, isDirectMessageChannel: true },
      };

      await render(
        <template>
          <PracticeCompletionButton @outletArgs={{outletArgs}} />
        </template>
      );

      assert.dom("[data-test-chat-complete-practice='77']").exists();
      await click("[data-test-chat-complete-practice='77']");

      assert.true(completedPut);
      assert.dom("[data-test-chat-practice-completed='77']").exists();
    });

    test("loads PM topic invitation and records completion credential", async function (assert) {
      let requestedPmTopicId = null;
      pretender.get(
        "/where-is-my-friends/practice-invitations/by-channel.json",
        (request) => {
          requestedPmTopicId = request.queryParams.pm_topic_id;
          return response({
            invitation: {
              id: 88,
              status: "accepted",
              completed_by_me: false,
              mutually_completed: false,
            },
          });
        }
      );
      pretender.put(
        "/where-is-my-friends/practice-invitations/88/complete.json",
        () =>
          response({
            invitation: {
              id: 88,
              status: "accepted",
              completed_by_me: true,
              mutually_completed: true,
            },
          })
      );

      const outletArgs = {
        topic: { id: 321, isPrivateMessage: true },
      };

      await render(
        <template>
          <PracticeCompletionTopicButton @outletArgs={{outletArgs}} />
        </template>
      );

      assert.strictEqual(requestedPmTopicId, "321");
      assert.dom("[data-test-chat-complete-practice='88']").exists();
      await click("[data-test-chat-complete-practice='88']");
      assert.dom("[data-test-chat-practice-completed='88']").exists();
    });

    test("offers impression tag proposal after mutual completion when enabled", async function (assert) {
      const modalStub = ModalStub.create();
      this.owner.unregister("service:modal");
      this.owner.register("service:modal", modalStub, { instantiate: false });
      this.siteSettings.where_is_my_friends_enabled = true;
      this.siteSettings.where_is_my_friends_user_tags_enabled = true;
      this.currentUser.set("id", 10);
      const currentUserId = this.currentUser.id;

      pretender.get(
        "/where-is-my-friends/practice-invitations/by-channel.json",
        () =>
          response({
            invitation: {
              id: 99,
              status: "accepted",
              sender: { id: currentUserId, username: "alice" },
              recipient: { id: currentUserId + 1, username: "bob" },
              completed_by_me: true,
              mutually_completed: true,
            },
          })
      );

      const outletArgs = {
        channel: { id: 66, isDirectMessageChannel: true },
      };

      await render(
        <template>
          <PracticeCompletionButton @outletArgs={{outletArgs}} />
        </template>
      );

      assert.dom("[data-test-chat-practice-completed='99']").exists();
      assert.dom("[data-test-chat-propose-partner-tag='99']").exists();
      await click("[data-test-chat-propose-partner-tag='99']");

      assert.strictEqual(modalStub.shownComponent, UserTagProposeDialog);
      assert.strictEqual(modalStub.shownOptions.model.username, "bob");

      modalStub.shownOptions.model.onProposed();
      await settled();
      assert.dom("[data-test-chat-propose-partner-tag='99']").doesNotExist();
      assert.dom("[data-test-chat-partner-tag-proposed='99']").exists();
    });

    test("hides impression tag proposal when disabled or not mutually completed", async function (assert) {
      this.siteSettings.where_is_my_friends_enabled = true;
      this.siteSettings.where_is_my_friends_user_tags_enabled = false;
      this.currentUser.set("id", 10);
      const currentUserId = this.currentUser.id;

      pretender.get(
        "/where-is-my-friends/practice-invitations/by-channel.json",
        () =>
          response({
            invitation: {
              id: 101,
              status: "accepted",
              sender: { id: currentUserId, username: "alice" },
              recipient: { id: currentUserId + 1, username: "bob" },
              completed_by_me: true,
              mutually_completed: true,
            },
          })
      );

      const outletArgs = {
        channel: { id: 77, isDirectMessageChannel: true },
      };

      await render(
        <template>
          <PracticeCompletionButton @outletArgs={{outletArgs}} />
        </template>
      );

      assert.dom("[data-test-chat-propose-partner-tag='101']").doesNotExist();

      this.siteSettings.where_is_my_friends_user_tags_enabled = true;
      pretender.get(
        "/where-is-my-friends/practice-invitations/by-channel.json",
        () =>
          response({
            invitation: {
              id: 102,
              status: "accepted",
              sender: { id: currentUserId, username: "alice" },
              recipient: { id: currentUserId + 1, username: "bob" },
              completed_by_me: true,
              mutually_completed: false,
            },
          })
      );

      const outletArgs2 = {
        channel: { id: 78, isDirectMessageChannel: true },
      };

      await render(
        <template>
          <PracticeCompletionButton @outletArgs={{outletArgs2}} />
        </template>
      );

      assert.dom("[data-test-chat-propose-partner-tag='102']").doesNotExist();
    });
  }
);
