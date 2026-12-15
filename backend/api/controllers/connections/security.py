"""Credential encryption and outbound network checks for external database connections."""

import ipaddress
import logging
import socket

import dns.resolver
from cryptography.fernet import Fernet, InvalidToken
from django.conf import settings

from api.errors import AppError
from database.models import AuditLog

logger = logging.getLogger(__name__)

# Never reachable, even when private hosts are allowed (cloud metadata, multicast, etc.).
ALWAYS_BLOCKED_NETWORKS = [
    ipaddress.ip_network("169.254.0.0/16"),
    ipaddress.ip_network("fe80::/10"),
    ipaddress.ip_network("0.0.0.0/8"),
    ipaddress.ip_network("224.0.0.0/4"),
    ipaddress.ip_network("ff00::/8"),
]

BLOCKED_HOSTNAMES = {
    "metadata.google.internal",
    "metadata.internal",
    "instance-data",
    "169.254.169.254",
}


def _fernet():
    return Fernet(settings.CREDENTIALS_ENCRYPTION_KEY.encode())


def encrypt_secret(value):
    return _fernet().encrypt(value.encode()).decode() if value else ""


def decrypt_secret(token):
    if not token:
        return ""
    try:
        return _fernet().decrypt(token.encode()).decode()
    except InvalidToken:
        raise AppError("Stored credentials could not be decrypted. Please re-enter the password.") from None


def encrypt_bytes(data):
    return _fernet().encrypt(data)


def decrypt_bytes(token):
    return _fernet().decrypt(token)


def validate_port(port):
    """Validate port number is within valid TCP/UDP range."""
    try:
        port_num = int(port)
        if not (1 <= port_num <= 65535):
            raise ValueError()
        return port_num
    except (ValueError, TypeError):
        raise AppError("Port must be a valid integer between 1 and 65535.")


def ensure_host_allowed(host, use_srv=False):
    """Reject hosts that resolve to blocked or (unless allowed) private/loopback addresses."""
    cleaned_host = str(host).strip().lower()
    if cleaned_host in BLOCKED_HOSTNAMES:
        raise AppError("This host is not allowed.")

    for address in _resolve(host, use_srv):
        ip = ipaddress.ip_address(address.split("%")[0])  # drop IPv6 zone id
        if any(ip in network for network in ALWAYS_BLOCKED_NETWORKS) or ip.is_unspecified:
            raise AppError("This host is not allowed.")
        is_internal = ip.is_private or ip.is_loopback or ip.is_reserved
        if is_internal and not settings.ALLOW_PRIVATE_DB_HOSTS:
            raise AppError("Connections to private or local network addresses are disabled on this server.")


def _resolve(host, use_srv):
    hostnames = [host.strip("[]")]
    try:
        if use_srv:
            answers = dns.resolver.resolve(f"_mongodb._tcp.{host}", "SRV", lifetime=5)
            hostnames = [str(answer.target).rstrip(".") for answer in answers]
        return {info[4][0] for name in hostnames for info in socket.getaddrinfo(name, None)}
    except (socket.gaierror, dns.exception.DNSException):
        raise AppError("Could not resolve the database host.") from None


def sanitize_audit_details(details):
    """Scrub passwords, tokens, API keys, or raw row results from audit logs."""
    if not isinstance(details, dict):
        return {}
    sanitized = {}
    blocked_keys = {"password", "secret", "token", "api_key", "apikey", "private_key", "rows", "records"}
    for k, v in details.items():
        if any(b in k.lower() for b in blocked_keys):
            sanitized[k] = "[REDACTED]"
        elif isinstance(v, dict):
            sanitized[k] = sanitize_audit_details(v)
        elif isinstance(v, (list, tuple)):
            sanitized[k] = f"[{len(v)} items]" if len(v) > 20 else v
        else:
            sanitized[k] = v
    return sanitized


def log_audit_event(user, action, resource_type, resource_id="", status="success", ip_address="", details=None):
    """Audit logging has been removed."""
    return None


def get_client_ip(request):
    """Safely extract remote IP address from request."""
    if not request:
        return ""
    x_forwarded_for = request.META.get("HTTP_X_FORWARDED_FOR")
    if x_forwarded_for:
        return x_forwarded_for.split(",")[0].strip()
    return request.META.get("REMOTE_ADDR", "")
