import { service } from "@ember/service";
import { ajax } from "discourse/lib/ajax";
import DiscourseRoute from "discourse/routes/discourse";

export default class WhereIsMyFriendsInterestsRoute extends DiscourseRoute {
  @service currentUser;
  @service router;
  @service siteSettings;

  redirect() {
    if (
      !this.currentUser ||
      !this.siteSettings.where_is_my_friends_enabled ||
      !this.siteSettings.where_is_my_friends_interest_onboarding_enabled
    ) {
      this.router.replaceWith("discovery");
    }
  }

  model() {
    return ajax("/where-is-my-friends/recommendations.json");
  }
}
