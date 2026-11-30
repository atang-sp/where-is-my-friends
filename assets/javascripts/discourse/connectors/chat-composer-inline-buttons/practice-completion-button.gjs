import Component from "@glimmer/component";
import PracticeCompletionControl from "discourse/plugins/where-is-my-friends/discourse/components/practice-completion-control";

export default class PracticeCompletionButton extends Component {
  static shouldRender(args, { currentUser, siteSettings }) {
    return Boolean(
      currentUser &&
      siteSettings.where_is_my_friends_enabled &&
      siteSettings.where_is_my_friends_practice_invitations_enabled &&
      args?.channel?.isDirectMessageChannel
    );
  }

  <template>
    <PracticeCompletionControl @chatChannelId={{@outletArgs.channel.id}} />
  </template>
}
