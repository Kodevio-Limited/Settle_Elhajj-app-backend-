from django.urls import path
from . import views, auth_views, public_views, plan_views, extra_views

urlpatterns = [
    # ---- Auth & account ----
    path("auth/request-otp/", auth_views.request_otp, name="api_request_otp"),
    path("auth/verify-otp/", auth_views.verify_otp, name="api_verify_otp"),
    path("auth/admin-login/", auth_views.admin_login, name="api_admin_login"),
    path("auth/social/", auth_views.social_auth, name="api_social_auth"),
    path("auth/logout/", auth_views.logout, name="api_logout"),
    path("me/", auth_views.me, name="api_me"),
    path("consents/", auth_views.consents, name="api_consents"),

    # ---- Public endpoints (mobile app) ----
    path("journey/", views.journey, name="api_journey"),
    path("tasks/<slug:key>/", views.task_detail, name="api_task_detail"),
    path("tasks/<slug:key>/report/", public_views.task_report, name="api_task_report"),
    path("public/stages/", public_views.public_stages, name="api_public_stages"),
    path("explore/", public_views.explore, name="api_explore"),
    path("explore/places/", public_views.explore_places, name="api_explore_places"),
    path("explore/events/", public_views.explore_events, name="api_explore_events"),
    path("explore/passes/", public_views.explore_passes, name="api_explore_passes"),
    path("explore/offers/", public_views.explore_offers, name="api_explore_offers"),
    path("places/nearby/", public_views.places_nearby, name="api_places_nearby"),
    path("public/pathways/", public_views.public_pathways, name="api_public_pathways"),
    path("public/pathways/<slug:key>/", public_views.public_pathway_detail, name="api_public_pathway_detail"),
    path("public/guides/", public_views.public_guides, name="api_public_guides"),
    path("public/guides/<slug:key>/", public_views.public_guide_detail, name="api_public_guide_detail"),
    path("public/layout/<slug:key>/", public_views.screen_layout, name="api_public_layout"),
    path("public/translations/", public_views.public_translations, name="api_public_translations"),
    path("public/settings/", extra_views.public_settings, name="api_public_settings"),
    path("public/offers/<slug:key>/click/", public_views.offer_click, name="api_offer_click"),
    path("content/version/", public_views.content_version, name="api_content_version"),
    path("search/", public_views.search, name="api_search"),

    # ---- Onboarding, household & personal plan ----
    path("onboarding/household/", plan_views.onboarding_household, name="api_onboarding_household"),
    path("household/", plan_views.household_api, name="api_household"),
    path("household/members/", plan_views.household_members_api, name="api_household_members"),
    path("household/members/<uuid:member_id>/", plan_views.household_member_detail, name="api_household_member_detail"),
    path("plan/", plan_views.plan_view, name="api_plan"),
    path("plan/tasks/<slug:key>/state/", plan_views.task_state, name="api_plan_task_state"),
    path("plan/checklist/", plan_views.checklist_view, name="api_plan_checklist"),
    path("plan/checklist/<uuid:item_id>/tick/", plan_views.checklist_tick, name="api_plan_checklist_tick"),
    path("plan/reminders/", plan_views.reminders_api, name="api_plan_reminders"),
    path("plan/reminders/<uuid:reminder_id>/", plan_views.reminder_detail, name="api_plan_reminder_detail"),
    path("plan/saved/", plan_views.saved_api, name="api_plan_saved"),
    path("plan/saved/<uuid:saved_id>/", plan_views.saved_detail, name="api_plan_saved_detail"),
    path("plan/recalculate/", plan_views.recalculate_api, name="api_plan_recalculate"),
    path("plan/changes/", plan_views.plan_changes, name="api_plan_changes"),
    path("plan/notices/<uuid:notice_id>/seen/", plan_views.plan_notice_seen, name="api_plan_notice_seen"),
    path("account/export/", plan_views.account_export, name="api_account_export"),
    path("account/export/pdf/", plan_views.account_export_pdf, name="api_account_export_pdf"),
    path("account/pause/", plan_views.account_pause, name="api_account_pause"),
    path("account/delete/", plan_views.account_delete, name="api_account_delete"),

    # ---- Admin dashboard endpoints (require admin token) ----
    path("dashboard/stats/", views.dashboard_stats, name="api_dashboard_stats"),
    path("dashboard/search/", views.dashboard_search, name="api_dashboard_search"),
    path("dashboard/analytics/", extra_views.analytics_api, name="api_dashboard_analytics"),

    # Translations, rules builder, settings, notices
    path("translations/", extra_views.translations_api, name="api_translations"),
    path("translations/entities/", extra_views.translations_entities, name="api_translation_entities"),
    path("translations/<int:pk>/", extra_views.translation_detail, name="api_translation_detail"),
    path("rules/", extra_views.rules_api, name="api_rules"),
    path("rules/test/", extra_views.rules_test, name="api_rules_test"),
    path("rules/<uuid:task_id>/", extra_views.rule_detail, name="api_rule_detail"),
    path("ops/settings/", extra_views.settings_api, name="api_ops_settings"),
    path("ops/notices/", extra_views.notices_api, name="api_ops_notices"),
    path("ops/notices/<uuid:notice_id>/", extra_views.notice_detail, name="api_ops_notice_detail"),
    path("ops/sources/check/", extra_views.sources_check, name="api_ops_sources_check"),

    # Stages
    path("stages/", views.stages_api, name="api_stages"),
    path("stages/<slug:key>/", views.stage_detail_api, name="api_stage_detail"),

    # Tasks
    path("tasks-manage/", views.tasks_api, name="api_tasks_manage"),
    path("tasks-manage/<uuid:task_id>/", views.task_admin_detail, name="api_task_admin_detail"),
    path("tasks-manage/<uuid:task_id>/status/", views.task_change_status, name="api_task_change_status"),
    path("tasks-manage/<uuid:task_id>/preview/", views.task_preview, name="api_task_preview"),
    path("tasks-manage/<uuid:task_id>/blocks/", views.add_task_block, name="api_add_task_block"),
    path("tasks-manage/<uuid:task_id>/checklist/", views.task_checklist_api, name="api_task_checklist"),
    path("tasks-manage/<uuid:task_id>/checklist/<uuid:item_id>/", views.task_checklist_item_api, name="api_task_checklist_item"),

    # Blocks
    path("block-types/", views.block_types_api, name="api_block_types"),
    path("blocks/<uuid:block_id>/", views.block_detail_api, name="api_block_detail"),

    # Places & Locations
    path("places/", views.places_api, name="api_places"),
    path("places/<uuid:place_id>/", views.place_detail_manage_api, name="api_place_detail_manage"),
    path("place-categories/", views.place_categories_api, name="api_place_categories"),
    path("provinces/", views.provinces_api, name="api_provinces"),
    path("cities/", views.cities_api, name="api_cities"),

    # Events, Free passes & Guides
    path("events/", views.events_api, name="api_events"),
    path("events/<uuid:event_id>/", views.event_detail_manage_api, name="api_event_detail_manage"),
    path("passes/", views.passes_api, name="api_passes"),
    path("passes/<uuid:pass_id>/", views.pass_detail_manage_api, name="api_pass_detail_manage"),
    path("guides/", views.guides_api, name="api_guides"),
    path("guides/<uuid:guide_id>/", views.guide_detail_manage_api, name="api_guide_detail_manage"),

    # Pathways
    path("pathways/", views.pathways_api, name="api_pathways"),
    path("pathways/<uuid:pathway_id>/", views.pathway_detail_manage_api, name="api_pathway_detail_manage"),

    # Partners & Offers
    path("partners/", views.partners_api, name="api_partners"),
    path("partners/<uuid:partner_id>/", views.partner_detail_manage_api, name="api_partner_detail_manage"),
    path("offers/", views.offers_api, name="api_offers"),
    path("offers/<uuid:offer_id>/", views.offer_detail_manage_api, name="api_offer_detail_manage"),

    # Layout & Screens
    path("screens/", views.screens_api, name="api_screens"),

    # Users
    path("users/", views.users_api, name="api_users"),
    path("users/<uuid:user_id>/", views.user_detail_api, name="api_user_detail"),

    # Ops & Quality
    path("ops/reports/", views.content_reports_api, name="api_reports"),
    path("ops/reports/<uuid:report_id>/status/", views.report_update_status, name="api_report_update_status"),
    path("ops/sources/", views.official_sources_api, name="api_sources"),
    path("ops/audit/", views.audit_logs_api, name="api_audit_logs"),
]
