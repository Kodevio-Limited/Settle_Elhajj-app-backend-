"""Regression tests for UAT fixes (roles, admin CRUD gaps, account audit)."""
from django.contrib.auth import get_user_model
from django.utils import timezone
from rest_framework.test import APITestCase

from apps.content.models import Stage, Task
from apps.core.models import City, ContentStatus, Province
from apps.ops.models import AuditLog
from apps.partners.models import Partner
from apps.places.models import PlaceCategory

User = get_user_model()


class UatRegressionTests(APITestCase):
    @classmethod
    def setUpTestData(cls):
        cls.province = Province.objects.create(code="ON", name="Ontario")
        cls.city = City.objects.create(province=cls.province, name="Toronto", lat=43.65, lng=-79.38)
        cls.stage = Stage.objects.create(key="status", title="Status", sort_order=1, status=ContentStatus.PUBLISHED)
        cls.task = Task.objects.create(key="sin", title="SIN", stage=cls.stage, status=ContentStatus.PUBLISHED)
        cls.cat = PlaceCategory.objects.create(key="serviceontario", title="ServiceOntario")
        cls.super = User.objects.create_user(username="super@test.ca", email="super@test.ca",
                                              password="StrongPass123", admin_role="super_admin",
                                              is_staff=True, is_superuser=True)
        cls.editor = User.objects.create_user(username="editor@test.ca", email="editor@test.ca",
                                               password="StrongPass123", admin_role="editor", is_staff=True)
        cls.reviewer = User.objects.create_user(username="reviewer@test.ca", email="reviewer@test.ca",
                                                 password="StrongPass123", admin_role="reviewer", is_staff=True)

    def login(self, user):
        from rest_framework.authtoken.models import Token
        token, _ = Token.objects.get_or_create(user=user)
        self.client.credentials(HTTP_AUTHORIZATION=f"Token {token.key}")

    def test_role_permissions_enforced_server_side(self):
        # editor: allowed content, denied user management
        self.login(self.editor)
        self.assertEqual(self.client.get("/api/v1/tasks-manage/").status_code, 200)
        self.assertEqual(self.client.get("/api/v1/users/").status_code, 403)
        self.assertEqual(self.client.post("/api/v1/users/", {"email": "x@test.ca", "password": "StrongPass123"}, format="json").status_code, 403)
        # reviewer: read-only + report status update
        self.login(self.reviewer)
        self.assertEqual(self.client.get("/api/v1/tasks-manage/").status_code, 200)
        self.assertEqual(self.client.post("/api/v1/tasks-manage/", {"key": "x", "title": "X", "stage_key": "status"}, format="json").status_code, 403)
        from apps.ops.models import ContentReport
        report = ContentReport.objects.create(note="test")
        self.assertEqual(self.client.post(f"/api/v1/ops/reports/{report.id}/status/", {"status": "verified"}, format="json").status_code, 200)
        # super admin: user management allowed
        self.login(self.super)
        self.assertEqual(self.client.get("/api/v1/users/").status_code, 200)

    def test_create_staff_requires_password_and_unique(self):
        self.login(self.super)
        bad = self.client.post("/api/v1/users/", {"email": "new@test.ca", "username": "new@test.ca",
                                                    "admin_role": "editor"}, format="json")
        self.assertEqual(bad.status_code, 400)
        good = self.client.post("/api/v1/users/", {"email": "new@test.ca", "username": "new@test.ca",
                                                     "admin_role": "editor", "password": "StrongPass123"}, format="json")
        self.assertEqual(good.status_code, 201)
        dup = self.client.post("/api/v1/users/", {"email": "new@test.ca", "username": "new@test.ca",
                                                    "admin_role": "editor", "password": "StrongPass123"}, format="json")
        self.assertEqual(dup.status_code, 400)

    def test_offers_generate_unique_keys_and_hide_inactive_partner(self):
        self.login(self.super)
        p = Partner.objects.create(name="QA-Partner", active=True)
        r1 = self.client.post("/api/v1/offers/", {"partner_id": str(p.id), "title": "QA Offer",
                                                   "status": "published"}, format="json")
        self.assertEqual(r1.status_code, 201)
        self.assertTrue(r1.data["key"])
        r2 = self.client.post("/api/v1/offers/", {"partner_id": str(p.id), "title": "QA Offer",
                                                   "status": "published"}, format="json")
        self.assertEqual(r2.status_code, 201)
        self.assertNotEqual(r1.data["key"], r2.data["key"])
        offers = self.client.get("/api/v1/explore/").data["offers"]
        self.assertTrue(any(o["id"] == r1.data["id"] for o in offers))
        p.active = False
        p.save()
        offers = self.client.get("/api/v1/explore/").data["offers"]
        self.assertFalse(any(o["id"] == r1.data["id"] for o in offers))

    def test_place_hours_and_coord_verified(self):
        self.login(self.super)
        r = self.client.post("/api/v1/places/", {
            "key": "qa-place", "name": "QA Place", "kind": "service", "category_key": "serviceontario",
            "city": "Toronto", "lat": 43.65, "lng": -79.38, "status": "published",
            "hours": {"mon": "9-5"}, "coord_verified": True,
        }, format="json")
        self.assertEqual(r.status_code, 201)
        pid = r.data["id"]
        d = self.client.get(f"/api/v1/places/{pid}/").data
        self.assertEqual(d["hours"], {"mon": "9-5"})
        self.assertTrue(d["coord_verified"])
        u = self.client.patch(f"/api/v1/places/{pid}/", {"hours": {"tue": "10-4"}, "coord_verified": False}, format="json")
        self.assertEqual(u.status_code, 200)
        d = self.client.get(f"/api/v1/places/{pid}/").data
        self.assertEqual(d["hours"], {"tue": "10-4"})
        self.assertFalse(d["coord_verified"])

    def test_event_dates_roundtrip(self):
        self.login(self.super)
        r = self.client.post("/api/v1/events/", {
            "key": "qa-event", "title": "QA Event", "when_text": "QA day",
            "starts_at": "2027-01-01T10:00:00Z", "ends_at": "2027-01-01T12:00:00Z", "status": "published",
        }, format="json")
        self.assertEqual(r.status_code, 201)
        d = self.client.get(f"/api/v1/events/{r.data['id']}/").data
        self.assertTrue(d["starts_at"].startswith("2027-01-01T10:00:00"))
        self.assertTrue(d["ends_at"].startswith("2027-01-01T12:00:00"))

    def test_task_rule_applies_to_and_preview(self):
        self.login(self.super)
        r = self.client.post("/api/v1/tasks-manage/", {
            "key": "qa-rule-task", "title": "QA Rule Task", "stage_key": "status",
            "status": "draft", "applies_to": "student",
            "rule": {"all": [{"field": "household.move_stage", "op": "eq", "value": "approved"}]},
        }, format="json")
        self.assertEqual(r.status_code, 201)
        tid = r.data["id"]
        d = self.client.get(f"/api/v1/tasks-manage/{tid}/").data
        self.assertEqual(d["applies_to"], "student")
        self.assertEqual(d["rule"]["all"][0]["field"], "household.move_stage")
        preview = self.client.get(f"/api/v1/tasks-manage/{tid}/preview/")
        self.assertEqual(preview.status_code, 200)
        self.assertTrue(preview.data["preview"])

    def test_account_delete_writes_audit_log(self):
        self.login(self.editor)
        # create household first
        self.client.post("/api/v1/onboarding/household/", {"province": "Ontario", "city": "Toronto",
                                                            "members": [{"name": "QA-User", "relationship": "self", "age": 30}]},
                         format="json")
        before = AuditLog.objects.filter(entity_type="user", action="delete").count()
        self.assertEqual(self.client.post("/api/v1/account/delete/", {}, format="json").status_code, 200)
        after = AuditLog.objects.filter(entity_type="user", action="delete").count()
        self.assertEqual(after, before + 1)
