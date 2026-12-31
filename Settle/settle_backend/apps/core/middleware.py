"""Middleware for infrastructure health probes."""

from django.conf import settings


class HealthCheckHostMiddleware:
    """Allow load-balancer health checks that use a container IP as Host header.

    Traefik's service healthcheck can call the container directly with a Host
    header that is not in ALLOWED_HOSTS (e.g. the container IP). Only the
    unauthenticated /api/health/ probe is normalised; application traffic still
    goes through normal ALLOWED_HOSTS validation.
    """

    def __init__(self, get_response):
        self.get_response = get_response

    def __call__(self, request):
        if request.path == "/api/health/":
            allowed = getattr(settings, "ALLOWED_HOSTS", [])
            if allowed and "*" not in allowed:
                request.META["HTTP_HOST"] = allowed[0]
        return self.get_response(request)
