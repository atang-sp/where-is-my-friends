import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { next } from "@ember/runloop";
import { ajax } from "discourse/lib/ajax";
import { clipboardCopy } from "discourse/lib/utilities";
import { i18n } from "discourse-i18n";
import LocationModeDialog from "../components/location-mode-dialog";
import VirtualLocationPicker from "../components/virtual-location-picker";
import { createClientTelemetry } from "./client-telemetry";
import {
  buildDiscoveryRadiusButtons,
  buildDisplayCityGroups,
  buildFilterGroups,
  buildResultsSummary,
  buildVisibleUsers,
} from "./location-discovery/results-presenter";
import {
  buildCityNormalizationHint,
  buildCityPreview,
  buildParticipantProof,
  buildPreviewRadiusButtons,
} from "./location-discovery/setup-helpers";
import { getCurrentPositionAsync } from "./where-is-my-friends-geolocation";

export default class LocationDiscoveryWorkflow {
  @tracked city;
  @tracked region;
  @tracked location;
  @tracked discoveryState;
  @tracked users = [];
  @tracked cityGroups = [];
  @tracked loading = false;
  @tracked error = null;
  @tracked gpsFallback = false;
  @tracked memberFilter = "";
  @tracked showRegion;
  @tracked inviteFeedback = null;
  @tracked notifyCity;
  @tracked notifyNearby;
  @tracked nearbyCityCount = 0;
  @tracked nearbyCityCountSuppressed = false;
  @tracked resultsLimited = false;
  @tracked expandedRadius = false;
  @tracked originalRadiusKm = null;
  @tracked expandedRadiusKm = null;
  @tracked mutualIntentFallback = false;
  @tracked autoCity = null;
  @tracked activeFilters = {};
  @tracked mutualOnly = false;
  @tracked highlightUsername = null;
  @tracked networkPreview = null;
  @tracked previewLoading = false;
  @tracked selectedPreviewRadius = null;
  @tracked composeUrl = null;
  @tracked serverLocalTopicSearchUrl = null;
  resultsRequestId = 0;
  previewRequestId = 0;

  constructor({
    model,
    currentUser,
    modal,
    router,
    siteSettings,
    transport = ajax,
    telemetry = createClientTelemetry(),
    geolocate = getCurrentPositionAsync,
    copyToClipboard = clipboardCopy,
    currentLocation = window.location,
    schedule = next,
  }) {
    this.model = model;
    this.currentUser = currentUser;
    this.modal = modal;
    this.router = router;
    this.siteSettings = siteSettings;
    this.transport = transport;
    this.telemetry = telemetry;
    this.geolocate = geolocate;
    this.copyToClipboard = copyToClipboard;
    this.currentLocation = currentLocation;
    this.schedule = schedule;

    const autoCity =
      this.router?.currentRoute?.queryParams?.auto_city ??
      new URLSearchParams(this.currentLocation.search).get("auto_city");
    this.highlightUsername =
      this.router?.currentRoute?.queryParams?.highlight ??
      new URLSearchParams(this.currentLocation.search).get("highlight") ??
      null;
    this.city =
      this.model.location?.city ??
      autoCity ??
      this.model.profile_location ??
      "";
    this.autoCity = autoCity && !this.model.location ? autoCity : null;
    this.region = this.model.location?.region ?? "";
    this.showRegion = Boolean(this.region);
    this.location = this.model.location;
    this.discoveryState = this.model.state;
    this.notifyCity =
      this.currentUser?.user_option?.where_is_my_friends_notify_city ?? true;
    this.notifyNearby =
      this.currentUser?.user_option?.where_is_my_friends_notify_nearby ?? true;

    this.intents = Object.freeze({
      initialize: this.initialize,
      setup: Object.freeze({
        change: this.changeSetup,
        previewCity: this.previewCity,
        save: this.saveCity,
        trackLocalTopic: this.trackLocalTopicCompose,
      }),
      results: Object.freeze({
        copyInvite: this.copyInvite,
        changeFilter: this.selectFilter,
        changeRadius: this.selectDiscoveryRadius,
        connect: this.trackConnection,
        manageLocation: this.manageLocation,
        openLocalTopic: this.trackLocalTopicOpen,
        composeLocalTopic: this.trackLocalTopicCompose,
        setMemberFilter: this.setMemberFilter,
        toggleCityNotifications: this.toggleNotifyCity,
      }),
    });
  }

  get view() {
    return {
      mode: this.isSetup ? "setup" : "results",
      discoveryState: this.discoveryState,
      error: this.error,
      setup: this.isSetup ? this.setupState : null,
      results: this.isSetup ? null : this.resultsState,
    };
  }

  get setupState() {
    return {
      proof: this.participantProof,
      directory: {
        visible: this.hasCityDirectory,
        value: this.cityDirectory,
        options: this.cityOptions,
      },
      form: {
        autoCity: this.autoCity,
        city: this.city,
        cityPreview: this.cityPreview,
        normalizationHint: this.cityNormalizationHint,
        region: this.region,
        showRegion: this.showRegion,
      },
      preview: {
        value: this.networkPreview,
        loading: this.previewLoading,
        radiusButtons: this.previewRadiusButtons,
        joinLabel: this.previewJoinLabel,
      },
      notifications: {
        city: this.notifyCity,
        nearby: this.notifyNearby,
      },
      saving: this.loading,
    };
  }

  get resultsState() {
    return {
      location: {
        value: this.location,
        radiusButtons: this.discoveryRadiusButtons,
        gpsFallback: this.gpsFallback,
        virtualEnabled: this.model.settings?.virtual_location_enabled ?? false,
      },
      status: {
        loading: this.loading,
        hasUsers: this.hasUsers,
        hasVisibleUsers: this.hasVisibleUsers,
        isEmpty: this.isEmpty,
        isLimited: this.isLimited,
        resultsLimited: this.resultsLimited,
        expandedRadius: this.expandedRadius,
        originalRadiusKm: this.originalRadiusKm,
        expandedRadiusKm: this.expandedRadiusKm,
        mutualIntentFallback: this.mutualIntentFallback,
        summary: this.resultsSummary,
      },
      discovery: {
        chatEnabled: this.chatEnabled,
        cityGroups: this.displayCityGroups,
        filterGroups: this.filterGroups,
        hasActiveFilters: this.hasActiveFilters,
        hasFilterableFields: this.hasFilterableFields,
        hasMutualIntentCandidates: this.hasMutualIntentCandidates,
        mutualOnly: this.mutualOnly,
        memberFilter: this.memberFilter,
        showMemberFilter: this.showMemberFilter,
      },
      empty: {
        inviteFeedback: this.inviteFeedback,
        nearbyCityCount: this.nearbyCityCount,
        nearbyCityCountSuppressed: this.nearbyCityCountSuppressed,
        notifyCity: this.notifyCity,
        participantProof: this.participantProof,
      },
      localTopic: {
        actionUrl: this.localTopicActionUrl,
        searchUrl: this.localTopicSearchUrl,
        compose: this.localTopicComposeAction,
        city: this.location.city,
      },
    };
  }

  get isSetup() {
    return this.discoveryState === "setup";
  }

  get isEmpty() {
    return this.discoveryState === "empty";
  }

  get isLimited() {
    return this.discoveryState === "limited";
  }

  get availableUsers() {
    const username =
      this.currentUser?.username ?? this.model.current_user?.username;
    return this.users.filter((user) => user.username !== username);
  }

  get hasUsers() {
    return this.availableUsers.length > 0;
  }

  get hasVisibleUsers() {
    return this.visibleUsers.length > 0;
  }

  get showMemberFilter() {
    return this.availableUsers.length >= 10;
  }

  get chatEnabled() {
    return this.siteSettings.chat_enabled && this.currentUser?.has_chat_enabled;
  }

  get visibleUsers() {
    return buildVisibleUsers({
      availableUsers: this.availableUsers,
      memberFilter: this.memberFilter,
      chatEnabled: this.chatEnabled,
      filterableFields: this.filterableFields,
      highlightUsername: this.highlightUsername,
    });
  }

  get displayCityGroups() {
    return buildDisplayCityGroups({
      cityGroups: this.cityGroups,
      visibleUsers: this.visibleUsers,
      rawUsers: this.users,
      location: this.location,
    });
  }

  get resultsSummary() {
    return buildResultsSummary({
      city: this.location.city,
      count: this.availableUsers.length,
      expandedRadius: this.expandedRadius,
      expandedRadiusKm: this.expandedRadiusKm,
      discoveryRadiusKm: this.discoveryRadiusKm,
    });
  }

  get discoveryRadiusKm() {
    return (
      this.location?.discovery_radius_km ??
      this.model.settings?.default_discovery_radius_km ??
      100
    );
  }

  get discoveryRadiusOptions() {
    return this.model.settings?.discovery_radius_options_km ?? [50, 100, 200];
  }

  get discoveryRadiusButtons() {
    return buildDiscoveryRadiusButtons(
      this.discoveryRadiusOptions,
      this.discoveryRadiusKm
    );
  }

  get filterableFields() {
    return this.model.filterable_fields ?? [];
  }

  get hasFilterableFields() {
    return this.filterableFields.length > 0;
  }

  get hasActiveFilters() {
    return (
      Object.values(this.activeFilters).some((val) =>
        Array.isArray(val) ? val.length > 0 : Boolean(val)
      ) || this.mutualOnly
    );
  }

  get hasMutualIntentCandidates() {
    return (
      this.mutualOnly ||
      this.filterableFields.some((field) => field.name === "想认识") ||
      this.availableUsers.some((user) => user.mutual_intent_match)
    );
  }

  get filterGroups() {
    return buildFilterGroups(this.filterableFields, this.activeFilters);
  }

  get participantProof() {
    return buildParticipantProof(this.model.active_participants);
  }

  get cityDirectory() {
    return this.model.city_directory ?? null;
  }

  get hasCityDirectory() {
    return Boolean(
      this.cityDirectory?.active?.length || this.cityDirectory?.growing?.length
    );
  }

  get cityOptions() {
    return this.model.city_catalogue ?? this.model.city_suggestions ?? [];
  }

  get previewRadiusButtons() {
    return buildPreviewRadiusButtons(
      this.networkPreview,
      this.selectedPreviewRadius
    );
  }

  get previewJoinLabel() {
    return i18n("where_is_my_friends.join_preview_city", {
      city: this.networkPreview?.city?.city ?? this.city,
    });
  }

  get localTopicSearchUrl() {
    return (
      this.serverLocalTopicSearchUrl ??
      `/search?q=${encodeURIComponent(this.location?.city ?? "")}`
    );
  }

  get localTopicComposeUrl() {
    return this.composeUrl;
  }

  get localTopicComposeAction() {
    return Boolean(this.composeUrl) && (this.isEmpty || this.isLimited);
  }

  get localTopicActionUrl() {
    return this.localTopicComposeAction
      ? this.localTopicComposeUrl
      : this.localTopicSearchUrl;
  }

  get cityPreview() {
    return buildCityPreview({
      city: this.city,
      suggestions: this.model.city_suggestions,
      threshold: this.model.settings?.aggregate_privacy_threshold ?? 3,
    });
  }

  get cityNormalizationHint() {
    return buildCityNormalizationHint(this.city);
  }

  @action
  async initialize() {
    void this.telemetry.record("page_view");
    void this.telemetry.record("directory_viewed");
    const notificationSource = new URLSearchParams(
      this.currentLocation.search
    ).get("notification");
    if (notificationSource) {
      void this.telemetry.record("notification_opened");
    }
    if (this.discoveryState === "ready") {
      await this.loadResults();
    }
  }

  @action
  changeSetup(patch) {
    if (Object.hasOwn(patch, "city")) {
      this.city = patch.city;
      this.networkPreview = null;
      this.selectedPreviewRadius = null;
      this.previewRequestId += 1;
      this.previewLoading = false;
      this.serverLocalTopicSearchUrl = null;
    }
    if (Object.hasOwn(patch, "region")) {
      this.region = patch.region;
    }
    if (Object.hasOwn(patch, "showRegion")) {
      this.showRegion = patch.showRegion;
    }
    if (Object.hasOwn(patch, "notifyCity")) {
      this.notifyCity = patch.notifyCity;
    }
    if (Object.hasOwn(patch, "notifyNearby")) {
      this.notifyNearby = patch.notifyNearby;
    }
    if (Object.hasOwn(patch, "previewRadius")) {
      this.selectedPreviewRadius = patch.previewRadius;
    }
  }

  @action
  previewCity(city = this.city) {
    if (city !== this.city) {
      this.city = city;
    }
    return this.loadCityPreview(city);
  }

  async loadCityPreview(city) {
    const requestedCity = city.trim();
    if (!requestedCity) {
      return;
    }

    const requestId = ++this.previewRequestId;
    this.previewLoading = true;
    this.error = null;
    try {
      const response = await this.transport(
        "/where-is-my-friends/cities/preview.json",
        { data: { city: requestedCity } }
      );
      if (requestId !== this.previewRequestId) {
        return;
      }
      this.networkPreview = response;
      this.city = response.city?.city ?? requestedCity;
      this.selectedPreviewRadius =
        response.recommended_radius_km ??
        this.model.settings?.default_discovery_radius_km ??
        100;
      void this.telemetry.record("city_previewed");
    } catch (error) {
      if (requestId === this.previewRequestId) {
        this.error = this.errorMessage(error);
      }
    } finally {
      if (requestId === this.previewRequestId) {
        this.previewLoading = false;
      }
    }
  }

  @action
  setMemberFilter(value) {
    this.memberFilter = value;
  }

  @action
  async selectFilter(fieldKey, value) {
    if (fieldKey === "__reset") {
      this.activeFilters = {};
      this.mutualOnly = false;
      this.mutualIntentFallback = false;
      await this.loadResults();
      return;
    }

    if (fieldKey === "__mutual_only") {
      this.mutualOnly = Boolean(value);
      await this.loadResults();
      return;
    }

    const field = this.filterableFields.find((item) => item.key === fieldKey);
    const isMultiselect = field?.field_type === "multiselect";
    const newFilters = { ...this.activeFilters };

    if (value === null) {
      delete newFilters[fieldKey];
    } else if (isMultiselect) {
      const current = Array.isArray(newFilters[fieldKey])
        ? newFilters[fieldKey]
        : [];
      const nextValues = current.includes(value)
        ? current.filter((item) => item !== value)
        : [...current, value];
      if (nextValues.length > 0) {
        newFilters[fieldKey] = nextValues;
      } else {
        delete newFilters[fieldKey];
      }
    } else {
      newFilters[fieldKey] = value;
    }
    this.activeFilters = newFilters;
    await this.loadResults();
  }

  @action
  async saveCity() {
    if (!this.city.trim() || this.loading) {
      return;
    }

    this.loading = true;
    this.error = null;
    void this.telemetry.record("setup_started", { locationMode: "city" });

    try {
      const response = await this.transport(
        "/where-is-my-friends/locations.json",
        {
          type: "POST",
          data: {
            city: this.city.trim(),
            region: this.region.trim(),
            discovery_mode: "city",
            discovery_radius_km:
              this.selectedPreviewRadius ?? this.discoveryRadiusKm,
            notify_city: this.notifyCity,
            notify_nearby: this.notifyNearby,
          },
        }
      );
      this.location = response.location;
      this.discoveryState = response.state;
      this.networkPreview = null;
      void this.telemetry.record("radius_confirmed", { locationMode: "city" });
      void this.telemetry.record("location_saved", { locationMode: "city" });
      await this.loadResults();
    } catch (error) {
      this.error = this.errorMessage(error);
    } finally {
      this.loading = false;
    }
  }

  async loadResults() {
    const requestId = ++this.resultsRequestId;
    this.loading = true;
    this.error = null;

    try {
      const data = {};
      for (const [key, value] of Object.entries(this.activeFilters)) {
        if (Array.isArray(value)) {
          if (value.length > 0) {
            data[`filters[${key}]`] = value;
          }
        } else if (value !== null && value !== undefined) {
          data[`filters[${key}]`] = value;
        }
      }
      if (this.mutualOnly) {
        data.mutual_only = true;
      }
      const response = await this.transport(
        "/where-is-my-friends/locations/nearby.json",
        { data }
      );
      if (requestId !== this.resultsRequestId) {
        return;
      }
      this.users = response.users ?? [];
      this.cityGroups = response.city_groups ?? [];
      this.nearbyCityCount = response.nearby_city_count ?? 0;
      this.nearbyCityCountSuppressed =
        response.nearby_city_count_suppressed ?? false;
      this.resultsLimited = response.results_limited ?? false;
      this.expandedRadius = response.expanded_radius ?? false;
      this.originalRadiusKm = response.original_radius_km ?? null;
      this.expandedRadiusKm = response.expanded_radius_km ?? null;
      this.mutualIntentFallback = response.mutual_intent_fallback ?? false;
      this.composeUrl = response.local_topic_compose_url ?? null;
      this.serverLocalTopicSearchUrl = response.local_topic_search_url ?? null;
      this.discoveryState =
        this.availableUsers.length > 0
          ? "ready"
          : this.resultsLimited
            ? "limited"
            : "empty";
      void this.telemetry.record("results_viewed", {
        locationMode: this.location?.discovery_mode ?? "city",
        resultCount: this.availableUsers.length,
      });
    } catch (error) {
      if (requestId === this.resultsRequestId) {
        this.error = this.errorMessage(error);
      }
    } finally {
      if (requestId === this.resultsRequestId) {
        this.loading = false;
      }
    }
  }

  @action
  async selectDiscoveryRadius(radiusKm) {
    if (!this.location || this.loading || radiusKm === this.discoveryRadiusKm) {
      return;
    }

    this.loading = true;
    this.error = null;
    try {
      const response = await this.transport(
        "/where-is-my-friends/locations.json",
        {
          type: "POST",
          data: {
            city: this.location.city,
            region: this.location.region ?? "",
            discovery_mode: this.location.discovery_mode ?? "city",
            discovery_radius_km: radiusKm,
          },
        }
      );
      this.location = response.location;
      this.discoveryState = response.state;
      await this.loadResults();
    } catch (error) {
      this.error = this.errorMessage(error);
    } finally {
      this.loading = false;
    }
  }

  @action
  openAdvancedLocation() {
    this.gpsFallback = false;
    this.modal.show(LocationModeDialog, {
      model: {
        onGps: () => this.upgradeWithGps(),
        onMap: () => this.schedule(() => this.openMapPicker()),
      },
    });
  }

  @action
  manageLocation(command) {
    return {
      advanced: this.openAdvancedLocation,
      edit: this.editLocation,
      remove: this.removeLocation,
    }[command]?.();
  }

  @action
  openMapPicker() {
    this.modal.show(VirtualLocationPicker, {
      model: {
        settings: this.model.settings,
        onConfirm: (coordinates) => this.savePrecise("map", coordinates),
      },
    });
  }

  async upgradeWithGps() {
    this.loading = true;
    this.error = null;
    try {
      const position = await this.geolocate();
      await this.savePrecise("gps", {
        latitude: position.coords.latitude,
        longitude: position.coords.longitude,
        location_accuracy: position.coords.accuracy,
      });
    } catch {
      this.gpsFallback = true;
      this.loading = false;
    }
  }

  async savePrecise(discoveryMode, coordinates) {
    this.loading = true;
    this.error = null;
    try {
      const response = await this.transport(
        "/where-is-my-friends/locations.json",
        {
          type: "POST",
          data: {
            city: this.location.city,
            region: this.location.region ?? "",
            discovery_mode: discoveryMode,
            ...coordinates,
          },
        }
      );
      this.location = response.location;
      this.discoveryState = response.state;
      void this.telemetry.record("location_saved", {
        locationMode: discoveryMode,
      });
      await this.loadResults();
    } catch (error) {
      this.error = this.errorMessage(error);
    } finally {
      this.loading = false;
    }
  }

  @action
  editLocation() {
    this.resultsRequestId += 1;
    this.loading = false;
    this.error = null;
    this.discoveryState = "setup";
    this.showRegion = Boolean(this.region);
    this.users = [];
    this.cityGroups = [];
    this.memberFilter = "";
    this.activeFilters = {};
    this.mutualOnly = false;
    this.mutualIntentFallback = false;
    this.gpsFallback = false;
  }

  @action
  async removeLocation() {
    if (this.loading) {
      return;
    }

    this.resultsRequestId += 1;
    this.loading = true;
    this.error = null;
    try {
      await this.transport("/where-is-my-friends/locations.json", {
        type: "DELETE",
      });
      void this.telemetry.record("location_removed", {
        locationMode: this.location?.discovery_mode ?? "city",
      });
      this.location = null;
      this.users = [];
      this.cityGroups = [];
      this.composeUrl = null;
      this.serverLocalTopicSearchUrl = null;
      this.discoveryState = "setup";
      this.memberFilter = "";
      this.activeFilters = {};
      this.mutualOnly = false;
      this.mutualIntentFallback = false;
    } catch (error) {
      this.error = this.errorMessage(error);
    } finally {
      this.loading = false;
    }
  }

  @action
  trackConnection(eventName) {
    void this.telemetry.record(eventName, {
      locationMode: this.location?.discovery_mode ?? "city",
    });
  }

  @action
  trackLocalTopicOpen() {
    void this.telemetry.record("local_topic_opened", {
      locationMode: this.location?.discovery_mode ?? "city",
    });
  }

  @action
  trackLocalTopicCompose() {
    void this.telemetry.record("local_topic_interacted", {
      locationMode: this.location?.discovery_mode ?? "city",
    });
  }

  @action
  async copyInvite() {
    try {
      const url = new URL("/where-is-my-friends", this.currentLocation.href);
      if (this.location?.city) {
        url.searchParams.set("auto_city", this.location.city);
      }
      await this.copyToClipboard(url.href);
      this.inviteFeedback = i18n("where_is_my_friends.invite_copied");
    } catch {
      this.inviteFeedback = i18n("where_is_my_friends.invite_copy_failed");
    }
  }

  @action
  async toggleNotifyCity() {
    this.notifyCity = !this.notifyCity;
    try {
      await this.transport(`/u/${this.currentUser.username}.json`, {
        type: "PUT",
        data: {
          where_is_my_friends_notify_city: this.notifyCity,
        },
      });
    } catch {
      this.notifyCity = !this.notifyCity;
    }
  }

  errorMessage(error) {
    const response = error?.jqXHR?.responseJSON ?? error?.responseJSON;
    return response?.errors?.[0] ?? i18n("where_is_my_friends.generic_error");
  }
}
