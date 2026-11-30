import { i18n } from "discourse-i18n";
import { normalizeCityClient } from "../where-is-my-friends-city";

export function buildParticipantProof(participants) {
  if (!participants || participants.suppressed) {
    return i18n("where_is_my_friends.participant_proof_generic");
  }

  if (participants.city_count) {
    return i18n("where_is_my_friends.global_stats", {
      count: participants.count,
      city_count: participants.city_count,
    });
  }

  return i18n("where_is_my_friends.participant_proof_count", {
    count: participants.count,
  });
}

export function buildPreviewRadiusButtons(
  networkPreview,
  selectedPreviewRadius
) {
  return (networkPreview?.radius_options ?? []).map((option) => ({
    ...option,
    selected: option.radius_km === selectedPreviewRadius,
    label: option.counts_suppressed
      ? i18n("where_is_my_friends.preview_radius_counts_suppressed", {
          radius: option.radius_km,
        })
      : i18n("where_is_my_friends.preview_radius_summary", {
          radius: option.radius_km,
          active: option.recent_active_count,
          joined: option.joined_count,
        }),
  }));
}

export function buildCityPreview({ city, suggestions, threshold }) {
  const input = city.trim().toLowerCase();
  if (!input) {
    return null;
  }

  const normalizedInput = normalizeCityClient(input);
  const match = suggestions?.find(
    (suggestion) =>
      suggestion.city.toLowerCase() === input ||
      suggestion.city_key === normalizedInput
  );

  if (!Number.isFinite(match?.count) || match.count < 1) {
    return null;
  }

  if (match.count < threshold) {
    return null;
  }

  return i18n("where_is_my_friends.city_member_count", {
    count: match.count,
    city: match.city,
  });
}

export function buildCityNormalizationHint(city) {
  const raw = city.trim();
  if (!raw) {
    return null;
  }

  const normalized = normalizeCityClient(raw);
  const comparable = raw.replace(/\s+/g, " ").toLowerCase();
  if (normalized === comparable) {
    return null;
  }

  return i18n("where_is_my_friends.city_will_match_as", { normalized });
}
