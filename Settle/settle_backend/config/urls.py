from django.contrib import admin
from django.db import connection
from django.http import JsonResponse
from django.urls import path, include


def health(request):
    """Lightweight liveness/readiness probe for Traefik / Docker healthchecks."""
    try:
        with connection.cursor() as cursor:
            cursor.execute("SELECT 1")
        return JsonResponse({"status": "ok"})
    except Exception:
        return JsonResponse({"status": "error"}, status=503)


urlpatterns = [
    path("api/health/", health, name="health"),
    path("admin/", admin.site.urls),
    path("api/v1/", include("apps.api.urls")),
]
