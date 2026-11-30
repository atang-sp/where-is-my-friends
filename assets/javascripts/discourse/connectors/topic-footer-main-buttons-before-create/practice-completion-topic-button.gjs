import Component from "@glimmer/component";
import PracticeCompletionControl from "discourse/plugins/where-is-my-friends/discourse/components/practice-completion-control";

export default class PracticeCompletionTopicButton extends Component {
  static shouldRender(args, { currentUser, siteSettings }) {
    return Boolean(
      currentUser &&
      siteSettings.where_is_my_friends_enabled &&
      siteSettings.where_is_my_friends_practice_invitations_enabled &&
      (args?.topic?.isPrivateMessage ||
        args?.topic?.archetype === "private_message")
    );
  }

  <template>
    <PracticeCompletionControl
      @pmTopicId={{@outletArgs.topic.id}}
      @buttonClass="btn-default topic-footer-button"
    />
  </template>
}
