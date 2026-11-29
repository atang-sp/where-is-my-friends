import { ajax } from "discourse/lib/ajax";
import DiscourseRoute from "discourse/routes/discourse";
import { i18n } from "discourse-i18n";

export default class WhereIsMyFriendsGrowthRoute extends DiscourseRoute {
  titleToken() {
    return i18n("where_is_my_friends.admin.growth.title");
  }

  async model() {
    return ajax("/where-is-my-friends/debug-stats.json?days=30");
  }
}
