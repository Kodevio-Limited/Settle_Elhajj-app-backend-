"""Passwordless email OTP auth, social hooks, profile, and consent logging."""
import hashlib
import hmac
import random
import uuid
from datetime import timedelta

from django.conf import settings
from django.contrib.auth import authenticate, get_user_model
from django.core.mail import send_mail
from django.utils import timezone
from rest_framework import status
from rest_framework.authtoken.models import Token
from rest_framework.decorators import api_view, permission_classes
from rest_framework.permissions import AllowAny, IsAuthenticated
from rest_framework.response import Response

from apps.accounts.models import AuthIdentity, ConsentLog, EmailOTP
from .helpers import household_dict, latest_household, user_dict

User = get_user_model()
OTP_TTL_MINUTES = 10
MAX_OTP_ATTEMPTS = 6


def _normalize_email(email):
    return (email or "").strip().lower()


def _get_or_create_email_user(email):
    user = User.objects.filter(email__iexact=email).first()
    if user is None:
        username = email
        if User.objects.filter(username=username).exists():
            username = f"{email}_{uuid.uuid4().hex[:6]}"
        user = User.objects.create_user(username=username, email=email, password=None)
        user.set_unusable_password()
        user.save(update_fields=["password"])
    AuthIdentity.objects.get_or_create(user=user, provider=AuthIdentity.Provider.EMAIL, subject=email)
    return user


def _send_otp_email(email, code):
    try:
        send_mail(
            subject="Your Settle sign-in code",
            message=f"Your Settle verification code is {code}. It expires in {OTP_TTL_MINUTES} minutes.",
            from_email=getattr(settings, "DEFAULT_FROM_EMAIL", "no-reply@settle.app"),
            recipient_list=[email],
            fail_silently=True,
        )
    except Exception:
        pass


@api_view(["POST"])
@permission_classes([AllowAny])
def request_otp(request):
    email = _normalize_email(request.data.get("email"))
    if not email or "@" not in email or "." not in email.split("@")[-1]:
        return Response({"detail": "Enter a valid email address."}, status=status.HTTP_400_BAD_REQUEST)

    purpose = (request.data.get("purpose") or "sign_in")[:12]
    EmailOTP.objects.filter(email__iexact=email, consumed_at__isnull=True).update(consumed_at=timezone.now())
    code = f"{random.SystemRandom().randint(0, 999999):06d}"
    expires = timezone.now() + timedelta(minutes=OTP_TTL_MINUTES)
    EmailOTP.objects.create(email=email, code=code, purpose=purpose, expires_at=expires)
    _send_otp_email(email, code)

    payload = {"detail": "If that email is valid, a 6-digit code is on its way.", "expires_in": OTP_TTL_MINUTES * 60}
    # Development convenience: expose the code only when DEBUG is on.
    if getattr(settings, "DEBUG", False):
        payload["dev_code"] = code
    return Response(payload)


@api_view(["POST"])
@permission_classes([AllowAny])
def verify_otp(request):
    email = _normalize_email(request.data.get("email"))
    code = "".join(ch for ch in str(request.data.get("code") or "") if ch.isdigit())
    if not email or len(code) != 6:
        return Response({"detail": "Enter the 6-digit code."}, status=status.HTTP_400_BAD_REQUEST)

    otp = EmailOTP.objects.filter(email__iexact=email, consumed_at__isnull=True).order_by("-created_at").first()
    if not otp:
        return Response({"detail": "That code has expired. Request a new one."}, status=status.HTTP_400_BAD_REQUEST)
    if otp.expires_at < timezone.now():
        otp.consumed_at = timezone.now()
        otp.save(update_fields=["consumed_at"])
        return Response({"detail": "That code has expired. Request a new one."}, status=status.HTTP_400_BAD_REQUEST)

    otp.attempts += 1
    if not hmac.compare_digest(str(otp.code), code):
        if otp.attempts >= MAX_OTP_ATTEMPTS:
            otp.consumed_at = timezone.now()
        otp.save(update_fields=["attempts", "consumed_at"])
        return Response({"detail": "That code is not right. Check it and try again."}, status=status.HTTP_400_BAD_REQUEST)

    otp.consumed_at = timezone.now()
    otp.save(update_fields=["attempts", "consumed_at"])
    user = _get_or_create_email_user(email)
    if user.deleted_at:
        return Response({"detail": "This account was deleted."}, status=status.HTTP_400_BAD_REQUEST)
    token, _ = Token.objects.get_or_create(user=user)
    household = latest_household(user)
    return Response({
        "token": token.key,
        "user": user_dict(user),
        "household": household_dict(household) if household else None,
        "has_household": bool(household),
    })


@api_view(["POST"])
@permission_classes([AllowAny])
def admin_login(request):
    email = _normalize_email(request.data.get("email"))
    username = (request.data.get("username") or email or "").strip()
    password = request.data.get("password") or ""
    user = authenticate(request, username=username, password=password)
    if user is None and email:
        candidate = (User.objects.filter(email__iexact=email).first()
                     or User.objects.filter(username__iexact=username).first())
        if candidate and candidate.check_password(password):
            user = candidate
    if user is None or not (user.is_active and (user.admin_role or user.is_superuser or user.is_staff)):
        return Response({"detail": "Invalid email or password."}, status=status.HTTP_401_UNAUTHORIZED)
    token, _ = Token.objects.get_or_create(user=user)
    return Response({"token": token.key, "user": user_dict(user)})


@api_view(["POST"])
@permission_classes([AllowAny])
def social_auth(request):
    """Sign in with Apple/Google.

    Token verification requires provider credentials configured on the server.
    In development only, ALLOW_UNVERIFIED_SOCIAL=1 accepts a provider subject.
    """
    provider = (request.data.get("provider") or "").lower()
    if provider not in (AuthIdentity.Provider.APPLE, AuthIdentity.Provider.GOOGLE):
        return Response({"detail": "Unsupported provider."}, status=status.HTTP_400_BAD_REQUEST)

    allow_dev = str(getattr(settings, "ALLOW_UNVERIFIED_SOCIAL", "0")) in ("1", "true", "True")
    subject = (request.data.get("subject") or request.data.get("id_token") or "").strip()
    email = _normalize_email(request.data.get("email"))
    if not allow_dev:
        return Response(
            {"detail": "Social sign-in is not configured on this server. Use email code sign-in."},
            status=status.HTTP_501_NOT_IMPLEMENTED,
        )
    if not subject:
        return Response({"detail": "Missing provider token."}, status=status.HTTP_400_BAD_REQUEST)

    identity = AuthIdentity.objects.filter(provider=provider, subject=subject).select_related("user").first()
    if identity:
        user = identity.user
    else:
        user = None
        if email:
            user = User.objects.filter(email__iexact=email).first()
        if user is None:
            uname = email or f"{provider}_{hashlib.sha256(subject.encode()).hexdigest()[:12]}"
            user = User.objects.create_user(username=uname, email=email or None)
            user.set_unusable_password()
            user.save(update_fields=["password"])
        AuthIdentity.objects.create(user=user, provider=provider, subject=subject)
    token, _ = Token.objects.get_or_create(user=user)
    household = latest_household(user)
    return Response({
        "token": token.key,
        "user": user_dict(user),
        "household": household_dict(household) if household else None,
        "has_household": bool(household),
    })


@api_view(["POST"])
@permission_classes([IsAuthenticated])
def logout(request):
    Token.objects.filter(user=request.user).delete()
    return Response({"detail": "Signed out."})


@api_view(["GET", "PATCH", "DELETE"])
@permission_classes([IsAuthenticated])
def me(request):
    user = request.user
    if request.method == "GET":
        household = latest_household(user)
        return Response({
            "user": user_dict(user),
            "household": household_dict(household) if household else None,
            "consents": [{"kind": c.kind, "granted": c.granted, "created_at": c.created_at.isoformat()}
                         for c in user.consents.order_by("-created_at")[:20]],
        })
    if request.method == "PATCH":
        for field in ("first_name", "last_name"):
            if field in request.data:
                setattr(user, field, str(request.data[field])[:150])
        user.save(update_fields=["first_name", "last_name"])
        return Response({"user": user_dict(user)})
    # DELETE = soft delete + purge via account view is preferred; keep safe fallback
    return Response({"detail": "Use POST /account/delete/ to delete your account."},
                    status=status.HTTP_405_METHOD_NOT_ALLOWED)


@api_view(["GET", "POST"])
@permission_classes([AllowAny])
def consents(request):
    if request.method == "GET":
        if not request.user.is_authenticated:
            return Response([])
        return Response([{"kind": c.kind, "granted": c.granted, "created_at": c.created_at.isoformat()}
                         for c in request.user.consents.order_by("-created_at")[:50]])
    items = request.data.get("consents")
    if items is None:
        items = [{"kind": request.data.get("kind"), "granted": request.data.get("granted", False)}]
    saved = []
    if request.user.is_authenticated:
        for item in items:
            kind = str(item.get("kind") or "")[:20]
            if not kind:
                continue
            log = ConsentLog.objects.create(user=request.user, kind=kind, granted=bool(item.get("granted")))
            saved.append({"kind": log.kind, "granted": log.granted, "created_at": log.created_at.isoformat()})
    return Response({"consents": saved}, status=status.HTTP_201_CREATED if saved else status.HTTP_200_OK)
