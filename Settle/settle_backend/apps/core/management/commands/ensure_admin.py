"""Create, inspect, or reset the dashboard super admin account."""
import os

from django.contrib.auth import get_user_model
from django.core.management.base import BaseCommand, CommandError
from django.db import connection


class Command(BaseCommand):
    help = "Create or reset the Settle super admin and print account diagnostics."

    def add_arguments(self, parser):
        parser.add_argument("--email", default=os.environ.get("DJANGO_SUPERUSER_EMAIL", "admin@settle.ca"))
        parser.add_argument("--password", default=os.environ.get("DJANGO_SUPERUSER_PASSWORD", ""))
        parser.add_argument("--reset", action="store_true", help="Reset password and roles on an existing account")
        parser.add_argument("--list", action="store_true", help="Only list existing users")

    def handle(self, *args, **options):
        User = get_user_model()
        db = connection.settings_dict
        self.stdout.write(
            f"Database: engine={db.get('ENGINE')} name={db.get('NAME')} host={db.get('HOST') or 'local'}"
        )

        def describe(user):
            return (
                f"username={user.username!r} email={user.email!r} "
                f"admin_role={user.admin_role!r} is_active={user.is_active} "
                f"is_staff={user.is_staff} is_superuser={user.is_superuser} "
                f"deleted_at={user.deleted_at}"
            )

        users = list(User.objects.all().order_by("email", "username"))
        self.stdout.write(f"Found {len(users)} user account(s):")
        for u in users:
            self.stdout.write("  - " + describe(u))

        if options["list"]:
            return

        email = (options["email"] or "").strip().lower()
        password = options["password"] or ""
        if not email:
            raise CommandError("--email is required.")
        if not password:
            raise CommandError("Provide --password or set DJANGO_SUPERUSER_PASSWORD.")

        user = User.objects.filter(email__iexact=email).first() or User.objects.filter(username=email).first()
        if user is not None and not options["reset"]:
            self.stdout.write(self.style.WARNING(
                f"Account exists for {email}. Pass --reset to force password/role reset."
            ))
            return

        if user is None:
            user = User(username=email, email=email)
            self.stdout.write(f"Creating new admin account for {email}...")
        else:
            self.stdout.write(f"Updating existing account id={user.id} for {email}...")

        # Keep username == email so the same credentials work in both Django admin
        # (username field) and the Next.js dashboard (email field).
        username = email
        conflict = User.objects.filter(username=username).exclude(pk=user.pk).first()
        if conflict:
            username = f"{email}.admin"
        user.username = username
        user.email = email
        user.set_password(password)
        user.is_active = True
        user.is_staff = True
        user.is_superuser = True
        user.admin_role = "super_admin"
        user.paused = False
        user.deleted_at = None
        user.save()
        user.refresh_from_db()
        self.stdout.write(self.style.SUCCESS(
            f"ADMIN READY: {describe(user)} password_ok={user.check_password(password)}"
        ))
