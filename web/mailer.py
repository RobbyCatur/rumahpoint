"""Pengiriman email transaksional Rumah Point.

Dipakai hanya oleh web/app.py. Tidak ada kode verifikasi yang dicetak ke log
produksi. Untuk pengembangan lokal, set RP_MAIL_MODE=console agar isi email
(termasuk kode) tampil di terminal; mode itu tidak boleh dipakai di VPS publik.
"""
import os
import smtplib
import ssl
from email.message import EmailMessage

from database.auth import PURPOSE_DAFTAR, PURPOSE_LUPA_SANDI


class MailError(RuntimeError):
    """Kegagalan konfigurasi atau pengiriman yang aman ditampilkan ke pengguna."""


def _env(nama, bawaan=None):
    nilai = os.getenv(nama)
    return bawaan if nilai is None or not nilai.strip() else nilai.strip()


def _pesan_kode(email, kode, purpose):
    if purpose == PURPOSE_LUPA_SANDI:
        judul = "Kode reset kata sandi RumahPoint"
        pembuka = ("Kami menerima permintaan untuk mengatur ulang kata sandi "
                   "akun RumahPoint Anda.")
    else:
        judul = "Kode verifikasi email RumahPoint"
        pembuka = "Terima kasih sudah mendaftar di RumahPoint."
    teks = (
        f"{pembuka}\n\n"
        f"Kode verifikasi Anda: {kode}\n\n"
        "Kode berlaku 10 menit dan hanya dapat dipakai sekali. Jangan bagikan "
        "kode ini kepada siapa pun.\n\n"
        "Jika Anda tidak merasa meminta kode ini, abaikan email ini. Akun Anda "
        "tidak akan berubah tanpa kode tersebut.\n\n"
        "Salam,\nTim RumahPoint\n"
    )
    html = (
        "<p>" + pembuka + "</p>"
        f"<p style=\"font-size:24px;font-weight:700;letter-spacing:4px\">{kode}</p>"
        "<p>Kode berlaku <strong>10 menit</strong> dan hanya dapat dipakai sekali. "
        "Jangan bagikan kode ini kepada siapa pun.</p>"
        "<p>Jika Anda tidak merasa meminta kode ini, abaikan email ini.</p>"
        "<p>Salam,<br>Tim RumahPoint</p>"
    )
    return judul, teks, html


def kirim_email(ke, subjek, teks, html=None):
    """Kirim satu email. Raise MailError dengan pesan aman bila gagal."""
    mode = _env("RP_MAIL_MODE", "smtp").lower()
    if mode == "console":
        # Hanya untuk pengembangan lokal. Jangan aktifkan di VPS.
        print(f"[mail-console] ke={ke} subjek={subjek}\n{teks}")
        return
    if mode != "smtp":
        raise MailError("RP_MAIL_MODE harus 'smtp' atau 'console'")

    host = _env("SMTP_HOST")
    from_addr = _env("MAIL_FROM")
    if not host or not from_addr:
        raise MailError(
            "Pengiriman email belum dikonfigurasi (SMTP_HOST/MAIL_FROM). "
            "Hubungi admin RumahPoint.")

    port = int(_env("SMTP_PORT", "587"))
    user = _env("SMTP_USER", "")
    password = _env("SMTP_PASSWORD", "")
    reply_to = _env("MAIL_REPLY_TO", "")

    msg = EmailMessage()
    msg["From"] = from_addr
    msg["To"] = ke
    msg["Subject"] = subjek
    if reply_to:
        msg["Reply-To"] = reply_to
    msg.set_content(teks)
    if html:
        msg.add_alternative(html, subtype="html")

    try:
        if port == 465:
            with smtplib.SMTP_SSL(host, port, timeout=15,
                                  context=ssl.create_default_context()) as smtp:
                if user:
                    smtp.login(user, password)
                smtp.send_message(msg)
        else:
            with smtplib.SMTP(host, port, timeout=15) as smtp:
                smtp.ehlo()
                smtp.starttls(context=ssl.create_default_context())
                smtp.ehlo()
                if user:
                    smtp.login(user, password)
                smtp.send_message(msg)
    except (OSError, smtplib.SMTPException, ValueError) as e:
        # Jangan sertakan password atau isi kode di pesan/log.
        raise MailError("Email gagal dikirim. Coba lagi beberapa saat lagi.") from e


def kirim_kode_email(ke, kode, purpose):
    judul, teks, html = _pesan_kode(ke, kode, purpose)
    kirim_email(ke, judul, teks, html)
