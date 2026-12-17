"""Sinkronisasi akun: change feed berurutan + receipt idempoten + tombstone.

Seluruh filter pemilik diberikan guard JWT, tidak diterima dari payload klien.
Transaksi membungkus operasi, receipt, mirror history dan event secara atomik.
"""
import base64
import hashlib
import json
import math
import re
from datetime import datetime, timezone

ID = re.compile(r"^[A-Za-z0-9:_-]{1,160}$")
PROFILE_KEYS = {"photo", "draft", "region"}


def encoded(value):
    return json.dumps(value, sort_keys=True, separators=(",", ":"), allow_nan=False)


def valid_number(value, minimum, maximum):
    return (not isinstance(value, bool) and isinstance(value, (int, float))
            and math.isfinite(value) and minimum <= value <= maximum)


def validate_record(kind, key, value, deleted):
    if not isinstance(key, str) or not ID.fullmatch(key):
        raise ValueError("ID data tidak sah")
    if kind not in ("history", "profile"):
        raise ValueError("jenis data tidak sah")
    if kind == "profile" and key not in PROFILE_KEYS:
        raise ValueError("field profil tidak sah")
    if deleted:
        return
    if kind == "profile":
        if key == "photo":
            if value is None:
                return
            if not isinstance(value, str) or len(value) > 2_800_000:
                raise ValueError("foto maksimal 2 MB")
            try:
                photo = base64.b64decode(value, validate=True)
            except (ValueError, TypeError) as exc:
                raise ValueError("foto bukan base64 yang sah") from exc
            if len(photo) > 2_000_000 or not (
                photo.startswith(b"\xff\xd8\xff") or photo.startswith(b"\x89PNG\r\n\x1a\n")
                or (photo.startswith(b"RIFF") and photo[8:12] == b"WEBP")):
                raise ValueError("foto harus JPEG, PNG atau WebP maksimal 2 MB")
        elif key == "region":
            if value is not None and (not isinstance(value, dict) or
                set(value) != {"nama", "provinsi"} or any(
                    not isinstance(v, str) or not v.strip() or len(v) > 160
                    for v in value.values())):
                raise ValueError("wilayah tidak sah")
        elif key == "draft":
            if value is not None:
                if not isinstance(value, dict) or set(value) - {"lt", "lb", "kamar", "kamarMandi", "kondisi"}:
                    raise ValueError("draft tidak sah")
                for name in ("lt", "lb", "kamar", "kamarMandi"):
                    if name in value and not valid_number(value[name], 0, 100000):
                        raise ValueError("angka draft tidak sah")
                if "kondisi" in value and value["kondisi"] not in ("Baru", "Bekas"):
                    raise ValueError("kondisi tidak sah")
        return
    if not isinstance(value, dict):
        raise ValueError("riwayat harus objek")
    for name, lower, upper in (("luasM2", 0.01, 100000), ("luasBangunan", 0, 100000),
            ("jumlahKamar", 0, 10000), ("jumlahKamarMandi", 0, 10000),
            ("estimasiHarga", 1, 1e16), ("confidence", 0, 1)):
        if not valid_number(value.get(name), lower, upper):
            raise ValueError("angka riwayat tidak sah: " + name)
    for name in ("jumlahKamar", "jumlahKamarMandi", "estimasiHarga"):
        if value[name] != int(value[name]):
            raise ValueError("angka riwayat harus bulat: " + name)
    # `usiaBangunan`/`kondisi` metadata historis yang tidak dibawa model
    # Prediction (usia bukan fitur model). Boleh tidak dikirim klien.
    if "usiaBangunan" in value and not valid_number(value["usiaBangunan"], 0, 1000):
        raise ValueError("angka riwayat tidak sah: usiaBangunan")
    if value.get("kondisi", "Baru") not in ("Baru", "Bekas"):
        raise ValueError("kondisi tidak sah")
    if not isinstance(value.get("lokasiDidukung", False), bool):
        raise ValueError("metadata riwayat tidak sah")
    if value.get("kategori") not in ("Murah", "Mahal"):
        raise ValueError("kategori tidak sah")
    # Klien lama belum mengirim `sumber`; anggap entri "Cek harga rumah".
    if value.get("sumber", "prediksi") not in ("prediksi", "budget"):
        raise ValueError("sumber riwayat tidak sah")
    if value.get("budget") is not None and not valid_number(value["budget"], 1, 1e16):
        raise ValueError("budget riwayat tidak sah")
    for name in ("lokasi", "provinsi", "estimasiString", "rentangBawah", "rentangAtas"):
        if not isinstance(value.get(name), str) or len(value[name]) > 200:
            raise ValueError("teks riwayat tidak sah: " + name)
    if not value["lokasi"].strip():
        raise ValueError("lokasi wajib diisi")
    try:
        datetime.fromisoformat(value["createdAt"].replace("Z", "+00:00"))
    except (KeyError, ValueError, TypeError, AttributeError) as exc:
        raise ValueError("tanggal riwayat tidak sah") from exc
    if value.get("clientId") != key:
        raise ValueError("ID riwayat tidak cocok")
    if len(encoded(value)) > 16000:
        raise ValueError("riwayat terlalu besar")


def put_record(con, uid, kind, key, value, deleted=False):
    raw = None if deleted else encoded(value)
    cur = con.execute("INSERT INTO account_sync_events (user_id,kind,record_key,payload,deleted) VALUES (?,?,?,?,?)",
                      (uid, kind, key, raw, int(deleted)))
    con.execute("INSERT INTO account_sync_records VALUES (?,?,?,?,?,?) ON CONFLICT(user_id,kind,record_key) "
                "DO UPDATE SET payload=excluded.payload,deleted=excluded.deleted,revision=excluded.revision",
                (uid, kind, key, raw, int(deleted), cur.lastrowid))


def mirror_history(con, uid, key, value, deleted):
    if deleted:
        con.execute("DELETE FROM history WHERE user_id=? AND client_id=?", (uid, key))
        return
    city = con.execute("SELECT id FROM cities WHERE nama=? AND status='aktif'", (value["lokasi"],)).fetchone()
    sumber = value.get("sumber", "prediksi")
    usia = value.get("usiaBangunan", 0)
    if "kondisi" in value and value["kondisi"] == "Bekas" and not usia:
        usia = 10
    con.execute("INSERT OR IGNORE INTO history (user_id,client_id,city_id,lokasi,luas_m2,luas_bangunan,"
                "jumlah_kamar,jumlah_kamar_mandi,usia_bangunan,estimasi_harga,kategori_harga,confidence,"
                "sumber,budget) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?)",
                (uid, key, city[0] if city else None, value["lokasi"],
                 value["luasM2"], value["luasBangunan"], value["jumlahKamar"], value["jumlahKamarMandi"],
                 usia, value["estimasiHarga"], value["kategori"], value["confidence"],
                 sumber, value.get("budget") if sumber == "budget" else None))


def import_legacy(con, uid):
    for row in con.execute("SELECT h.*,c.provinsi FROM history h LEFT JOIN cities c ON c.id=h.city_id "
                           "WHERE h.user_id=? AND h.client_id IS NULL", (uid,)).fetchall():
        key = "server:" + str(row["id"])
        value = dict(clientId=key, luasM2=row["luas_m2"], luasBangunan=row["luas_bangunan"] or 0,
            jumlahKamar=row["jumlah_kamar"] or 0, jumlahKamarMandi=row["jumlah_kamar_mandi"] or 0,
            usiaBangunan=row["usia_bangunan"] or 0, kondisi="Bekas" if row["usia_bangunan"] else "Baru",
            lokasi=row["lokasi"], provinsi=row["provinsi"] or "", lokasiDidukung=False,
            estimasiHarga=round(row["estimasi_harga"]), estimasiString="", rentangBawah=str(row["rentang_bawah"] or ""),
            rentangAtas=str(row["rentang_atas"] or ""), kategori=row["kategori_harga"] or "Mahal",
            confidence=row["confidence"] or 0, createdAt=row["created_at"].replace(" ", "T") + "Z")
        put_record(con, uid, "history", key, value)
        con.execute("UPDATE history SET client_id=? WHERE id=? AND user_id=?", (key, row["id"], uid))


def synchronize(con, uid, data):
    if not isinstance(data, dict) or set(data) - {"cursor", "operations", "limit"}:
        raise ValueError("payload sinkronisasi tidak sah")
    cursor = data.get("cursor", 0)
    limit = data.get("limit", 100)
    ops = data.get("operations", [])
    if isinstance(cursor, bool) or not isinstance(cursor, int) or cursor < 0:
        raise ValueError("cursor tidak sah")
    if isinstance(limit, bool) or not isinstance(limit, int) or not 1 <= limit <= 200:
        raise ValueError("limit tidak sah")
    if not isinstance(ops, list) or len(ops) > 100:
        raise ValueError("maksimal 100 operasi")
    prepared = []
    for op in ops:
        if not isinstance(op, dict) or set(op) - {"id", "kind", "key", "value", "deleted"}:
            raise ValueError("operasi tidak sah")
        oid, kind, key = op.get("id"), op.get("kind"), op.get("key")
        deleted = op.get("deleted", False)
        if not isinstance(oid, str) or not ID.fullmatch(oid) or not isinstance(deleted, bool):
            raise ValueError("ID/status operasi tidak sah")
        validate_record(kind, key, op.get("value"), deleted)
        digest = hashlib.sha256(encoded(op).encode()).hexdigest()
        prepared.append((oid, kind, key, op.get("value"), deleted, digest))
    ack = []
    with con:
        # Reservasi write lock mencegah dua worker menerapkan operasi yang sama.
        con.execute("BEGIN IMMEDIATE")
        import_legacy(con, uid)
        for oid, kind, key, value, deleted, digest in prepared:
            receipt = con.execute("SELECT request_hash FROM account_sync_receipts WHERE user_id=? AND operation_id=?", (uid, oid)).fetchone()
            if receipt:
                if receipt[0] != digest:
                    raise ValueError("ID operasi sudah dipakai untuk data berbeda")
                ack.append(oid)
                continue
            previous = con.execute("SELECT deleted FROM account_sync_records WHERE user_id=? AND kind=? AND record_key=?", (uid, kind, key)).fetchone()
            # History immutable: upsert ulang tidak menggandakan dan tombstone menang.
            apply = kind == "profile" or previous is None or (deleted and not previous[0])
            if apply:
                put_record(con, uid, kind, key, value, deleted)
                if kind == "history":
                    mirror_history(con, uid, key, value, deleted)
            con.execute("INSERT INTO account_sync_receipts VALUES (?,?,?)", (uid, oid, digest))
            ack.append(oid)
        rows = con.execute("SELECT * FROM account_sync_events WHERE user_id=? AND revision>? ORDER BY revision LIMIT ?",
                           (uid, cursor, limit + 1)).fetchall()
    more = len(rows) > limit
    rows = rows[:limit]
    return dict(ack=ack, cursor=rows[-1]["revision"] if rows else cursor, has_more=more,
        changes=[dict(kind=r["kind"], key=r["record_key"], value=json.loads(r["payload"]) if r["payload"] else None,
                      deleted=bool(r["deleted"]), revision=r["revision"]) for r in rows])
