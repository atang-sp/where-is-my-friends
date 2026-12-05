import { relativeAge } from "discourse/lib/formatter";
import { i18n } from "discourse-i18n";

const INTEREST_FIELD_NAME = "想认识";

const BAND_ORDER = Object.freeze({
  same_city: 0,
  under_5: 1,
  nearby: 2,
  "5_to_20": 3,
  moderate: 4,
  over_20: 5,
  far: 6,
});

export function buildVisibleUsers({
  availableUsers,
  memberFilter,
  chatEnabled,
  filterableFields,
  highlightUsername,
}) {
  const query = memberFilter.trim().toLocaleLowerCase();
  const users = query
    ? availableUsers.filter((user) =>
        [user.name, user.username].some((value) =>
          value?.toLocaleLowerCase().includes(query)
        )
      )
    : availableUsers;

  return [...users]
    .sort(
      (a, b) =>
        (BAND_ORDER[a.distance_band ?? "same_city"] ?? 99) -
        (BAND_ORDER[b.distance_band ?? "same_city"] ?? 99)
    )
    .map((user) => {
      const lastActiveLabel = user.last_seen_at
        ? relativeAge(new Date(user.last_seen_at), { format: "tiny" })
        : null;
      let activityLabel = null;
      if (user.online) {
        activityLabel = i18n("where_is_my_friends.online_now");
      } else if (lastActiveLabel) {
        activityLabel = i18n("where_is_my_friends.seen_recently", {
          time: lastActiveLabel,
        });
      }

      return {
        ...user,
        is_highlighted:
          Boolean(highlightUsername) &&
          user.username?.toLowerCase() === highlightUsername.toLowerCase(),
        distance_label:
          (user.distance_band ?? "same_city") === "same_city"
            ? null
            : i18n(`where_is_my_friends.distance_bands.${user.distance_band}`),
        action_url: chatEnabled
          ? `/chat/new-message?recipients=${encodeURIComponent(user.username)}`
          : user.message_url,
        activity_label: activityLabel,
        attribute_items: filterableFields
          .map((field) => {
            const value = user.custom_fields?.[field.name];
            return value
              ? {
                  name: field.name,
                  value,
                  is_interest: field.name === INTEREST_FIELD_NAME,
                }
              : null;
          })
          .filter(Boolean)
          .sort((a, b) => Number(a.is_interest) - Number(b.is_interest)),
        inactive: user.activity_status === "inactive",
      };
    });
}

export function buildDisplayCityGroups({
  cityGroups,
  visibleUsers,
  rawUsers,
  location,
}) {
  const visibleMap = new Map(visibleUsers.map((user) => [user.username, user]));
  const groups = cityGroups.length
    ? cityGroups
    : [
        {
          city: location?.city,
          city_key: location?.city,
          distance_band: "same_city",
          approximate_distance_km: null,
          recent_active_count: visibleUsers.filter((user) => !user.inactive)
            .length,
          joined_count: visibleUsers.length,
          users: rawUsers,
          synthetic: true,
        },
      ];

  return groups
    .map((group) => {
      const users = group.users
        .map((user) => visibleMap.get(user.username))
        .filter(Boolean);
      const sameCity = group.distance_band === "same_city";
      return {
        ...group,
        users,
        heading_label: sameCity
          ? i18n("where_is_my_friends.city_group_same", { city: group.city })
          : i18n("where_is_my_friends.city_group_nearby", {
              city: group.city,
              distance: group.approximate_distance_km,
            }),
        counts_label: i18n("where_is_my_friends.city_group_counts", {
          active: group.recent_active_count,
          joined: group.joined_count,
        }),
      };
    })
    .filter((group) => group.users.length > 0);
}

export function buildResultsSummary({
  city,
  count,
  expandedRadius,
  expandedRadiusKm,
  discoveryRadiusKm,
}) {
  return i18n(
    count === 1
      ? "where_is_my_friends.results_count_one"
      : "where_is_my_friends.results_count_other",
    {
      city,
      count,
      radius: expandedRadius ? expandedRadiusKm : discoveryRadiusKm,
    }
  );
}

export function buildDiscoveryRadiusButtons(options, currentRadiusKm) {
  return options.map((radius) => ({
    radius,
    selected: radius === currentRadiusKm,
    label: i18n("where_is_my_friends.discovery_radius_option", { radius }),
  }));
}

export function buildFilterGroups(filterableFields, activeFilters) {
  return filterableFields.map((field) => {
    const current = activeFilters[field.key];
    const isMultiselect = field.field_type === "multiselect";
    const hasValue = isMultiselect
      ? Array.isArray(current) && current.length > 0
      : Boolean(current);

    return {
      ...field,
      isMultiselect,
      buttons: [
        {
          value: null,
          label: i18n("where_is_my_friends.filter_all"),
          selected: !hasValue,
        },
        ...field.options.map((option) => ({
          value: option,
          label: option,
          selected: isMultiselect
            ? Array.isArray(current) && current.includes(option)
            : current === option,
        })),
      ],
    };
  });
}
