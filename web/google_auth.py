"""Verifikasi Google ID token untuk Sign in with Google.

Hanya ID token yang dikirim mobile yang dipercaya; email/nama dari body request
tidak pernah dipakai sebagai identitas. `google-auth` memeriksa signature,
issuer, audience, dan masa berlaku. Tambahan di sini: email harus terverifikasi
Google dan `sub` wajib ada.
"""
import os


class GoogleAuthError(ValueError):
    """Token tidak sah atau bukan untuk aplikasi ini."""


class GoogleAuthConfigError(RuntimeError):
    """GOOGLE_CLIENT_ID belum diisi di server."""


def _client_id():
    nilai = (os.getenv("GOOGLE_CLIENT_ID") or "").strip()
    if not nilai:
        raise GoogleAuthConfigError(
            "Google Sign-In belum dikonfigurasi di server (GOOGLE_CLIENT_ID).")
    return nilai


def verifikasi_id_token(token, client_id=None):
    """Kembalikan klaim Google yang sudah diverifikasi. Raise error bila gagal."""
    if not token or not isinstance(token, str):
        raise GoogleAuthError("ID token Google tidak ada")
    audience = client_id or _client_id()
    try:
        from google.auth.transport import requests as google_requests
        from google.oauth2 import id_token
    except ImportError as e:
        raise GoogleAuthConfigError(
            "Dependency google-auth belum terpasang di server.") from e

    try:
        info = id_token.verify_oauth2_token(
            token, google_requests.Request(), audience=audience)
    except ValueError as e:
        raise GoogleAuthError("ID token Google tidak sah atau sudah kedaluwarsa") from e

    if info.get("iss") not in ("accounts.google.com", "https://accounts.google.com"):
        raise GoogleAuthError("Issuer token Google tidak dikenal")
    if not info.get("sub"):
        raise GoogleAuthError("Token Google tanpa identitas sub")
    if info.get("email_verified") not in (True, "true", "1", 1):
        raise GoogleAuthError("Email Google belum terverifikasi")
    if not info.get("email"):
        raise GoogleAuthError("Token Google tanpa email")
    return info
