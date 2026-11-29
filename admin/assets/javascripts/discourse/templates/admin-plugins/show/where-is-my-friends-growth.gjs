import DBreadcrumbsItem from "discourse/ui-kit/d-breadcrumbs-item";
import { i18n } from "discourse-i18n";
import GrowthReportDashboard from "discourse/plugins/where-is-my-friends/discourse/components/growth-report-dashboard";

export default <template>
  <DBreadcrumbsItem
    @path="/admin/plugins/where-is-my-friends/growth"
    @label={{i18n "where_is_my_friends.admin.growth.title"}}
  />
  <GrowthReportDashboard @initialStats={{@model}} />
</template>
