import Service from "@ember/service";
import { click, render } from "@ember/test-helpers";
import { module, test } from "qunit";
import { setupRenderingTest } from "discourse/tests/helpers/component-test";
import pretender, { response } from "discourse/tests/helpers/create-pretender";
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
  }
);
