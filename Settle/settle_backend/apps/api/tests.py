"""End-to-end API tests for auth, onboarding, plan, content and dashboard."""
from datetime import timedelta
from django.contrib.auth import get_user_model
from django.utils import timezone
from rest_framework.test import APITestCase

from apps.accounts.models import AuthIdentity, EmailOTP
from apps.content.models import ChecklistItem, Guide, Stage, Task, TaskDependency
from apps.core.models import City, ContentStatus, Province
from apps.ops.models import AuditLog
from apps.partners.models import Offer, Partner
from apps.pathways.models import Pathway, Profession, Regulator
from apps.places.models import Event, FreePass, Place, PlaceCategory
from apps.planner.models import MemberTask, Reminder, SavedItem

User = get_user_model()


class SettleApiTests(APITestCase):
    @classmethod
    def setUpTestData(cls):
        cls.province = Province.objects.create(code="ON", name="Ontario")
        cls.bc = Province.objects.create(code="BC", name="British Columbia")
        cls.city = City.objects.create(province=cls.province, name="Mississauga", lat=43.589, lng=-79.644)
        cls.stage1 = Stage.objects.create(key="status", title="Status", description="Arrival", sort_order=1,
                                          status=ContentStatus.PUBLISHED)
        cls.stage2 = Stage.objects.create(key="paperwork", title="Paperwork", description="IDs", sort_order=2,
                                          status=ContentStatus.PUBLISHED)
        cls.sin = Task.objects.create(key="sin", title="Apply for your SIN", summary="Service Canada",
                                      stage=cls.stage2, location_mode="nearby", status=ContentStatus.PUBLISHED,
                                      why_reasons=["Needed to work"])
        cls.cra = Task.objects.create(key="cra", title="Set up CRA account", stage=cls.stage2,
                                      status=ContentStatus.PUBLISHED)
        cls.ccb = Task.objects.create(key="ccb", title="Canada Child Benefit", stage=cls.stage2,
                                      status=ContentStatus.PUBLISHED, applies_to="adult")
        TaskDependency.objects.create(task=cls.cra, requires=cls.sin)
        TaskDependency.objects.create(task=cls.ccb, requires=cls.sin)
        cls.checklist = ChecklistItem.objects.create(task=cls.sin, text="Status document", sort_order=0)
        cls.draft_task = Task.objects.create(key="draft-task", title="Draft task", stage=cls.stage2,
                                             status=ContentStatus.DRAFT)
        cls.cat = PlaceCategory.objects.create(key="service-canada-centre", title="Service Canada Centre")
        cls.sin.place_category = cls.cat
        cls.sin.save(update_fields=["place_category"])
        cls.published_place = Place.objects.create(key="service-canada-1", kind="service", category=cls.cat,
                                                    name="Service Canada Centre", city=cls.city, lat=43.590,
                                                    lng=-79.640, status=ContentStatus.PUBLISHED)
        cls.draft_place = Place.objects.create(key="service-canada-draft", kind="service", category=cls.cat,
                                                name="Draft office", city=cls.city, lat=43.59, lng=-79.64,
                                                status=ContentStatus.DRAFT)
        cls.explore_place = Place.objects.create(key="explore-kariya", kind="explore", category=cls.cat,
                                                  name="Kariya Park", city=cls.city, lat=43.593, lng=-79.641,
                                                  status=ContentStatus.PUBLISHED, details={"Cost": "Free"})
        cls.event = Event.objects.create(key="event-skate", title="Fun skate", when_text="Saturday",
                                         city=cls.city, status=ContentStatus.PUBLISHED)
        cls.pass_item = FreePass.objects.create(key="pass-conservation", title="Conservation pass",
                                                status=ContentStatus.PUBLISHED)
        cls.partner = Partner.objects.create(name="Test Partner", active=True)
        cls.offer = Offer.objects.create(key="offer-bank", partner=cls.partner, title="Newcomer banking",
                                         code="SETTLE20", status=ContentStatus.PUBLISHED)
        cls.draft_offer = Offer.objects.create(key="offer-draft", partner=cls.partner, title="Draft offer",
                                               status=ContentStatus.DRAFT)
        cls.guide = Guide.objects.create(key="help", title="Trusted help", status=ContentStatus.PUBLISHED)
        cls.prof = Profession.objects.create(key="nurse", title="Registered nurse", noc_code="31301")
        cls.reg = Regulator.objects.create(name="CNO", province="ON")
        cls.pathway = Pathway.objects.create(profession=cls.prof, province="ON", regulator=cls.reg,
                                              status=ContentStatus.PUBLISHED)
        cls.admin = User.objects.create_user(username="admin@settle.ca", email="admin@settle.ca",
                                              password="AdminPass123!", admin_role="super_admin",
                                              is_staff=True, is_superuser=True)

    def _auth(self, user, token=None):
        if token is None:
            from rest_framework.authtoken.models import Token
            token, _ = Token.objects.get_or_create(user=user)
        self.client.credentials(HTTP_AUTHORIZATION=f"Token {token.key}")
        return token

    def _sign_in(self, email="newcomer@example.com"):
        res = self.client.post("/api/v1/auth/request-otp/", {"email": email}, format="json")
        self.assertEqual(res.status_code, 200)
        otp = EmailOTP.objects.filter(email=email).latest("created_at")
        res = self.client.post("/api/v1/auth/verify-otp/", {"email": email, "code": otp.code}, format="json")
        self.assertEqual(res.status_code, 200)
        self.client.credentials(HTTP_AUTHORIZATION=f"Token {res.data['token']}")
        return res.data

    def _onboard(self):
        payload = {
            "province": "Ontario", "city": "Mississauga", "move_stage": "arrived",
            "arrival_month": "September 2026", "priorities": ["Paperwork & IDs"],
            "members": [
                {"name": "Amina", "relationship": "self", "age": 34},
                {"name": "Yusuf", "relationship": "partner", "age": 36},
                {"name": "Zara", "relationship": "child", "age": 7},
            ],
        }
        res = self.client.post("/api/v1/onboarding/household/", payload, format="json")
        self.assertIn(res.status_code, (200, 201))
        return res.data

    # ---------------- Public content ----------------
    def test_journey_and_task_detail_only_include_published(self):
        res = self.client.get("/api/v1/journey/?province=ON")
        self.assertEqual(res.status_code, 200)
        keys = [t["key"] for s in res.data for t in s["tasks"]]
        self.assertIn("sin", keys)
        self.assertNotIn("draft-task", keys)
        detail = self.client.get("/api/v1/tasks/sin/?province=ON&lat=43.59&lng=-79.64")
        self.assertEqual(detail.status_code, 200)
        self.assertEqual(detail.data["title"], "Apply for your SIN")
        self.assertEqual(len(detail.data["checklist"]), 1)
        self.assertEqual(len(detail.data["nearby"]), 1)
        self.assertEqual(detail.data["nearby"][0]["name"], "Service Canada Centre")
        self.assertEqual(self.client.get("/api/v1/tasks/draft-task/").status_code, 404)

    def test_public_explore_hides_drafts_and_nearby_nodes(self):
        res = self.client.get("/api/v1/explore/")
        self.assertEqual(res.status_code, 200)
        self.assertEqual([p["key"] for p in res.data["places"]], ["explore-kariya"])
        self.assertEqual(len(res.data["events"]), 1)
        self.assertEqual(len(res.data["passes"]), 1)
        self.assertEqual([o["key"] for o in res.data["offers"]], ["offer-bank"])
        nearby = self.client.get("/api/v1/places/nearby/?lat=43.59&lng=-79.64")
        self.assertEqual(nearby.status_code, 200)
        self.assertEqual([p["key"] for p in nearby.data], ["service-canada-1"])
        self.assertIn("km", nearby.data[0])

    def test_search_public_and_reports(self):
        res = self.client.get("/api/v1/search/?q=SIN")
        self.assertEqual(res.status_code, 200)
        self.assertTrue(any(r["type"] == "task" and r["key"] == "sin" for r in res.data["results"]))
        res = self.client.get("/api/v1/search/?q=Kariya")
        self.assertTrue(any(r["type"] == "place" for r in res.data["results"]))
        rep = self.client.post("/api/v1/tasks/sin/report/", {"reason": "A link is broken", "note": "404"}, format="json")
        self.assertEqual(rep.status_code, 201)
        from apps.ops.models import ContentReport
        self.assertEqual(ContentReport.objects.count(), 1)

    def test_public_pathways_and_guides(self):
        paths = self.client.get("/api/v1/public/pathways/")
        self.assertEqual(paths.status_code, 200)
        self.assertEqual(paths.data[0]["key"], "nurse")
        detail = self.client.get("/api/v1/public/pathways/nurse/")
        self.assertEqual(detail.status_code, 200)
        self.assertEqual(detail.data["regulator"], "CNO")
        guides = self.client.get("/api/v1/public/guides/")
        self.assertEqual(guides.data[0]["key"], "help")

    # ---------------- Auth ----------------
    def test_otp_signin_and_me(self):
        data = self._sign_in()
        self.assertTrue(data["token"])
        self.assertFalse(data["has_household"])
        me = self.client.get("/api/v1/me/")
        self.assertEqual(me.status_code, 200)
        self.assertEqual(me.data["user"]["email"], "newcomer@example.com")
        AuthIdentity.objects.get(provider="email", subject="newcomer@example.com")

    def test_otp_rejects_bad_and_expired_codes(self):
        self.client.post("/api/v1/auth/request-otp/", {"email": "x@example.com"}, format="json")
        otp = EmailOTP.objects.filter(email="x@example.com").latest("created_at")
        bad = self.client.post("/api/v1/auth/verify-otp/", {"email": "x@example.com", "code": "000000"}, format="json")
        self.assertEqual(bad.status_code, 400)
        otp.expires_at = timezone.now() - timedelta(minutes=1)
        otp.save(update_fields=["expires_at"])
        expired = self.client.post("/api/v1/auth/verify-otp/", {"email": "x@example.com", "code": otp.code}, format="json")
        self.assertEqual(expired.status_code, 400)

    def test_social_auth_disabled_by_default(self):
        res = self.client.post("/api/v1/auth/social/", {"provider": "google", "subject": "abc", "email": "g@example.com"}, format="json")
        self.assertEqual(res.status_code, 501)

    def test_consents_logged(self):
        self._sign_in()
        res = self.client.post("/api/v1/consents/", {"consents": [
            {"kind": "terms", "granted": True}, {"kind": "analytics", "granted": False}
        ]}, format="json")
        self.assertEqual(res.status_code, 201)
        me = self.client.get("/api/v1/me/")
        kinds = {c["kind"] for c in me.data["consents"]}
        self.assertIn("terms", kinds)
        self.assertIn("analytics", kinds)

    # ---------------- Onboarding & plan ----------------
    def test_onboarding_builds_household_and_plan(self):
        self._sign_in()
        data = self._onboard()
        self.assertEqual(data["household"]["city"], "Mississauga")
        self.assertEqual(len(data["household"]["members"]), 3)
        self.assertTrue(data["plan"]["summary"]["total"] > 0)
        plan = self.client.get("/api/v1/plan/")
        self.assertEqual(plan.status_code, 200)
        self.assertEqual(len(plan.data["members"]), 3)
        sin_entry = next(t for s in plan.data["stages"] for t in s["tasks"] if t["key"] == "sin")
        cra_entry = next(t for s in plan.data["stages"] for t in s["tasks"] if t["key"] == "cra")
        self.assertTrue(all(m["locked"] for m in cra_entry["members"]))
        # Complete SIN for everyone -> CRA unlocks
        res = self.client.post("/api/v1/plan/tasks/sin/state/", {"state": "done"}, format="json")
        self.assertEqual(res.status_code, 200)
        plan2 = self.client.get("/api/v1/plan/").data
        sin2 = next(t for s in plan2["stages"] for t in s["tasks"] if t["key"] == "sin")
        cra2 = next(t for s in plan2["stages"] for t in s["tasks"] if t["key"] == "cra")
        self.assertTrue(sin2["done"])
        self.assertTrue(all(not m["locked"] for m in cra2["members"]))

    def test_task_state_snooze_and_individual_member(self):
        self._sign_in()
        self._onboard()
        one = self.client.post("/api/v1/plan/tasks/sin/state/",
                               {"state": "done", "member_name": "Amina"}, format="json")
        self.assertEqual(one.status_code, 200)
        plan = self.client.get("/api/v1/plan/").data
        sin_entry = next(t for s in plan["stages"] for t in s["tasks"] if t["key"] == "sin")
        states = {m["member_name"]: m["state"] for m in sin_entry["members"]}
        self.assertEqual(states["Amina"], "done")
        self.assertEqual(states["Yusuf"], "todo")
        self.assertFalse(sin_entry["done"])
        snooze = self.client.post("/api/v1/plan/tasks/sin/state/",
                                  {"state": "snoozed", "member_name": "Yusuf"}, format="json")
        self.assertEqual(snooze.status_code, 200)
        bad = self.client.post("/api/v1/plan/tasks/sin/state/", {"state": "bogus"}, format="json")
        self.assertEqual(bad.status_code, 400)

    def test_checklist_ticks_reminders_and_saved(self):
        self._sign_in()
        self._onboard()
        items = self.client.get("/api/v1/plan/checklist/")
        self.assertEqual(items.status_code, 200)
        self.assertEqual(items.data["items"][0]["id"], str(self.checklist.id))
        tick = self.client.post(f"/api/v1/plan/checklist/{self.checklist.id}/tick/",
                                {"ticked": True, "member_name": "Amina"}, format="json")
        self.assertEqual(tick.status_code, 200)
        self.assertTrue(tick.data["ticked"])
        unchecked = self.client.post(f"/api/v1/plan/checklist/{self.checklist.id}/tick/",
                                     {"ticked": False, "member_name": "Amina"}, format="json")
        self.assertFalse(unchecked.data["ticked"])
        rem = self.client.post("/api/v1/plan/reminders/", {
            "task_key": "sin", "fire_at": (timezone.now() + timedelta(days=1)).isoformat()
        }, format="json")
        self.assertEqual(rem.status_code, 201)
        rems = self.client.get("/api/v1/plan/reminders/")
        self.assertEqual(len(rems.data), 1)
        deleted = self.client.delete(f"/api/v1/plan/reminders/{rem.data['id']}/")
        self.assertEqual(deleted.status_code, 200)
        saved = self.client.post("/api/v1/plan/saved/", {"item_type": "place", "key": "explore-kariya"}, format="json")
        self.assertEqual(saved.status_code, 201)
        self.assertEqual(saved.data["title"], "Kariya Park")
        lst = self.client.get("/api/v1/plan/saved/")
        self.assertEqual(len(lst.data), 1)
        self.assertEqual(self.client.delete(f"/api/v1/plan/saved/{saved.data['id']}/").status_code, 200)

    def test_life_event_recalculates_plan_and_adds_change(self):
        self._sign_in()
        self._onboard()
        res = self.client.post("/api/v1/plan/recalculate/",
                               {"event": "moved_province", "province": "BC"}, format="json")
        self.assertEqual(res.status_code, 200)
        self.assertEqual(res.data["household"]["province"], "BC")
        changes = self.client.get("/api/v1/plan/changes/")
        self.assertEqual(changes.status_code, 200)
        self.assertEqual(changes.data[0]["event"], "moved_province")
        # birth of a child adds a member and their tasks
        add = self.client.post("/api/v1/household/members/",
                               {"name": "Baby", "relationship": "child", "age": 1}, format="json")
        self.assertEqual(add.status_code, 201)
        self.assertTrue(add.data["created"])
        plan = self.client.get("/api/v1/plan/").data
        self.assertEqual(len(plan["members"]), 4)
        # remove member
        mid = add.data["member_id"]
        self.assertEqual(self.client.delete(f"/api/v1/household/members/{mid}/").status_code, 200)
        self.assertEqual(len(self.client.get("/api/v1/plan/").data["members"]), 3)

    def test_plan_requires_authentication(self):
        self.assertEqual(self.client.get("/api/v1/plan/").status_code, 401)
        self.assertEqual(self.client.post("/api/v1/onboarding/household/", {}, format="json").status_code, 201)

    # ---------------- Account ----------------
    def test_account_pause_export_delete(self):
        self._sign_in()
        self._onboard()
        pause = self.client.post("/api/v1/account/pause/", {"paused": True}, format="json")
        self.assertEqual(pause.status_code, 200)
        self.assertTrue(pause.data["paused"])
        export = self.client.post("/api/v1/account/export/", {}, format="json")
        self.assertEqual(export.status_code, 200)
        self.assertEqual(export.data["format"], "json")
        self.assertIn("plan", export.data["data"])
        delete = self.client.post("/api/v1/account/delete/", {}, format="json")
        self.assertEqual(delete.status_code, 200)
        self.assertEqual(delete.data["status"], "deleted")
        self.assertFalse(User.objects.filter(email="newcomer@example.com").exists())
        # session token no longer works
        self.assertEqual(self.client.get("/api/v1/me/").status_code, 401)

    # ---------------- Dashboard auth & audit ----------------
    def test_dashboard_requires_admin_token(self):
        self.assertEqual(self.client.get("/api/v1/dashboard/stats/").status_code, 401)
        self._sign_in()
        self.assertEqual(self.client.get("/api/v1/dashboard/stats/").status_code, 403)

    def test_admin_login_stats_and_audit(self):
        login = self.client.post("/api/v1/auth/admin-login/",
                                 {"email": "admin@settle.ca", "password": "AdminPass123!"}, format="json")
        self.assertEqual(login.status_code, 200)
        self.client.credentials(HTTP_AUTHORIZATION=f"Token {login.data['token']}")
        stats = self.client.get("/api/v1/dashboard/stats/")
        self.assertEqual(stats.status_code, 200)
        self.assertGreaterEqual(stats.data["stats"]["total_tasks"], 3)
        before = AuditLog.objects.count()
        patch = self.client.patch(f"/api/v1/tasks-manage/{self.sin.id}/", {"title": "Apply for SIN (updated)"}, format="json")
        self.assertEqual(patch.status_code, 200)
        self.assertGreater(AuditLog.objects.count(), before)
        self.assertEqual(AuditLog.objects.latest("created_at").action, "update")
        # public app sees the update immediately
        public = self.client.get("/api/v1/tasks/sin/")
        self.assertEqual(public.data["title"], "Apply for SIN (updated)")

    def test_dashboard_content_crud_and_archive(self):
        login = self.client.post("/api/v1/auth/admin-login/",
                                 {"email": "admin@settle.ca", "password": "AdminPass123!"}, format="json")
        self.client.credentials(HTTP_AUTHORIZATION=f"Token {login.data['token']}")
        create = self.client.post("/api/v1/tasks-manage/", {
            "key": "new-task", "title": "New task", "stage_key": "paperwork", "status": "published"
        }, format="json")
        self.assertEqual(create.status_code, 201)
        tid = create.data["id"]
        self.assertEqual(self.client.get("/api/v1/tasks/new-task/").status_code, 200)
        archive = self.client.post(f"/api/v1/tasks-manage/{tid}/status/", {"status": "archived"}, format="json")
        self.assertEqual(archive.status_code, 200)
        self.assertEqual(self.client.get("/api/v1/tasks/new-task/").status_code, 404)
        # places create/publish makes nearby visible
        login2 = self.client.post("/api/v1/auth/admin-login/",
                                  {"email": "admin@settle.ca", "password": "AdminPass123!"}, format="json")
        self.client.credentials(HTTP_AUTHORIZATION=f"Token {login2.data['token']}")
        place = self.client.post("/api/v1/places/", {
            "key": "new-office", "name": "New Office", "kind": "service", "category_key": "serviceontario",
            "city": "Mississauga", "lat": 43.59, "lng": -79.64, "status": "published"
        }, format="json")
        self.assertEqual(place.status_code, 201)
        nearby = self.client.get("/api/v1/places/nearby/?lat=43.59&lng=-79.64").data
        self.assertTrue(any(p["key"] == "new-office" for p in nearby))

    def test_admin_manager_events_passes_guides_offers(self):
        login = self.client.post("/api/v1/auth/admin-login/",
                                 {"email": "admin@settle.ca", "password": "AdminPass123!"}, format="json")
        self.client.credentials(HTTP_AUTHORIZATION=f"Token {login.data['token']}")
        ev = self.client.post("/api/v1/events/", {"title": "New Event", "when_text": "Friday"}, format="json")
        self.assertEqual(ev.status_code, 201)
        self.assertEqual(self.client.get("/api/v1/events/").status_code, 200)
        ps = self.client.post("/api/v1/passes/", {"title": "New Pass"}, format="json")
        self.assertEqual(ps.status_code, 201)
        gd = self.client.post("/api/v1/guides/", {"title": "New Guide"}, format="json")
        self.assertEqual(gd.status_code, 201)
        self.assertEqual(self.client.get("/api/v1/offers/").status_code, 200)
        self.assertEqual(self.client.get("/api/v1/screens/").status_code, 200)
