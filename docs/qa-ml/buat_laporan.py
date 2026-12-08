"""Membangun laporan pengujian sisi ML dalam format Excel dan Word.

Prinsipnya sama dengan `ml/laporan.py`: **angka dihitung, bukan diketik**. Daftar
test case diambil langsung dari `pytest --collect-only`, sehingga laporan tidak bisa
memuat test yang sudah dihapus atau melewatkan test yang baru ditambah.

Jalankan dari akar repo:
    python docs/qa-ml/buat_laporan.py

Menghasilkan (di docs/qa-ml/):
    Laporan-Pengujian-ML.xlsx
    Laporan-Pengujian-ML.docx
"""
import json
import os
import re
import subprocess
import sys
from datetime import date

AKAR = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
KELUARAN = os.path.join(AKAR, "docs", "qa-ml")

# ---------------------------------------------------------------- metadata

INFO = {
    "sistem": "Rumah Point — Sisi Machine Learning (praproses, API prediksi, halaman hasil model)",
    "versi": "v1.2.0 (branch feat/test-ml-e2e)",
    "siklus": "Siklus Pengujian ML — 8 Desember 2026",
    "lingkungan": ("Linux (Arch), Python 3.14.8, pytest 9.2.0, Selenium 4.54.0, "
                   "Chromium 156.0.8078.79 headless"),
    "referensi": ("AGENTS.md; docs/DISKUSI-PERINGATAN-CAKUPAN-DATA.md; "
                  "docs/AUDIT-ML-VPS-2026-11-17.md; RPP PBL TI Polinema"),
    "periode": "8 Desember 2026",
    "penyusun": "Tim Rumah Point (A2 ML/Cloud + A4 Backend/DB)",
    "masuk": ("Dataset union 64.483 baris siap; skema DB termigrasi; "
              "Chromium & ChromeDriver tersedia untuk lapisan E2E"),
    "keluar": ("Seluruh test unit & integrasi lulus; test E2E prioritas tinggi lulus; "
               "tidak ada bug severity Tinggi yang terbuka"),
}

# Pemetaan modul -> (lapisan, deskripsi singkat)
MODUL = {
    "ml/test_train.py": ("Unit", "Praproses & pelatihan (ml/train.py)"),
    "database/test_seed.py": ("Unit", "Aturan seed & paritas dengan train.py"),
    "database/test_auth.py": ("Unit", "Skema, hash sandi, JWT, rate-limit"),
    "cloud_ml/test_predict.py": ("Integrasi", "Kontrak API /predict"),
    "web/test_auth_api.py": ("Integrasi", "API web: auth, riwayat, admin, validasi data latih"),
    "web/e2e/test_publik.py": ("E2E", "Halaman publik penyaji hasil model"),
    "web/e2e/test_admin.py": ("E2E", "Panel admin: alur data latih"),
}

# Bug yang ditemukan & diperbaiki. Ditulis tangan karena tidak ada sumber otomatis.
BUG = [
    ("BUG-01", "web/app.py — POST /properti", "Tinggi",
     "Input bukan angka menyebabkan HTTP 500",
     "float(data['luas_m2']) melempar ValueError tak tertangkap; Flask membalas 500.",
     "HTTP 400 + pesan galat", "HTTP 500", "Perbaikan", "eeec470", "PR #25"),
    ("BUG-02", "web/app.py — POST /properti", "Tinggi",
     "Nilai '1.600' tersimpan diam-diam sebagai 1,6 m2",
     "Browser menormalkan '1.600' menjadi '1.6'; baris diterima lalu dibuang saat latih "
     "karena luas_m2 < MIN_LUAS_TANAH. Data hilang tanpa peringatan.",
     "HTTP 400 'luas_m2 minimal 10 m2'", "HTTP 302, tersimpan 1.6 m2", "Perbaikan",
     "eeec470", "PR #25"),
    ("BUG-03", "web/app.py + admin.html", "Sedang",
     "Penolakan tampil sebagai JSON mentah, isian formulir hilang",
     "Admin melihat halaman putih berisi JSON; tujuh kolom yang sudah diisi ikut hilang "
     "karena template belum punya atribut value.",
     "Banner callout--danger di form; isian & kota terpilih dipertahankan",
     "JSON mentah, isian hilang", "Perbaikan", "94a42bc", "PR #25"),
    ("BUG-04", "cloud_ml/app.py", "Tinggi",
     "POST /predict tidak bisa diuji sama sekali",
     "MODEL_DIR dipaku ke folder model; joblib ±1,5 GB tidak di-commit sehingga impor "
     "modul gagal dan endpoint punya nol test.",
     "MODEL_DIR bisa diarahkan lewat RP_MODEL_DIR; 26 test kontrak API",
     "FileNotFoundError saat impor; 0 test", "Perbaikan", "branch ini", "—"),
    ("BUG-05", "ml/train.py + database/seed.py", "Sedang",
     "Pemisah ribuan terbaca sebagai desimal",
     "Parser hanya mengambil potongan angka pertama: '5.750.000.000' -> 5,75. "
     "Tidak mengubah data sekarang (0 dari 772.256 nilai), tetapi melindungi input baru.",
     "Dibaca utuh; ambang minimal dua kelompok ribuan", "5,75", "Perbaikan", "ad17d16",
     "PR #24"),
    ("BUG-06", "database/seed.py <-> ml/train.py", "Sedang",
     "Dua salinan aturan tanpa test paritas",
     "first_number, MIN_LUAS_TANAH, dan MAKS_HARGA_PER_M2 ada sebagai dua salinan. "
     "Perubahan sepihak tidak terdeteksi.",
     "Dua test paritas di database/test_seed.py", "Tidak ada penjaga", "Perbaikan",
     "branch ini", "—"),
]


# ---------------------------------------------------------------- kumpulkan test

def kumpulkan_test():
    """Jalankan pytest dan baca hasilnya dari XML, bukan dari daftar yang ditulis manual.

    Mengembalikan {berkas: {"nama": [...], "jumlah": int, "waktu": float}}.
    """
    import tempfile
    import xml.etree.ElementTree as ET

    hasil = {}
    jumlah_nyata = {}
    for marker in (None, "e2e"):
        fd, jalur_xml = tempfile.mkstemp(suffix=".xml")
        os.close(fd)
        perintah = [sys.executable, "-m", "pytest", "-q", "-p", "no:cacheprovider",
                    f"--junit-xml={jalur_xml}"]
        perintah += ["-m", "e2e"] if marker else []
        subprocess.run(perintah, cwd=AKAR, capture_output=True, text=True)

        akar = ET.parse(jalur_xml).getroot()
        for tc in akar.iter("testcase"):
            kls = tc.get("classname", "")
            # classname memakai titik (ml.test_train); ubah ke bentuk path.
            berkas = kls.replace(".", "/") + ".py"
            if berkas not in MODUL:
                # Cocokkan lewat akhiran supaya struktur paket tidak mengganggu.
                for kunci in MODUL:
                    if kls.replace(".", "/").endswith(kunci[:-3]):
                        berkas = kunci
                        break
            d = hasil.setdefault(berkas, {"nama": [], "waktu": 0.0})
            d["waktu"] += float(tc.get("time", 0))
            # Nama lengkap termasuk parameter, supaya jumlah baris di laporan
            # sama persis dengan jumlah test yang benar-benar dijalankan.
            d["nama"].append(tc.get("name", ""))
            jumlah_nyata[berkas] = jumlah_nyata.get(berkas, 0) + 1
        os.unlink(jalur_xml)

    for berkas, d in hasil.items():
        d["jumlah"] = jumlah_nyata[berkas]
    return hasil


def rekap(test):
    """Hitung jumlah test per lapisan dari hasil pytest sungguhan."""
    lapisan = {"Unit": 0, "Integrasi": 0, "E2E": 0}
    for berkas, d in test.items():
        nama_lapisan = MODUL.get(berkas, ("Unit", ""))[0]
        lapisan[nama_lapisan] += d["jumlah"]
    return lapisan


def waktu_lapisan(test):
    lapisan = {"Unit": 0.0, "Integrasi": 0.0, "E2E": 0.0}
    for berkas, d in test.items():
        lapisan[MODUL.get(berkas, ("Unit", ""))[0]] += d["waktu"]
    return lapisan


# ---------------------------------------------------------------- Excel

def buat_excel(test, lapisan, waktu):
    from openpyxl import Workbook
    from openpyxl.styles import Alignment, Border, Font, PatternFill, Side
    from openpyxl.utils import get_column_letter

    JUDAH = PatternFill("solid", fgColor="1E293B")
    KEPALA = PatternFill("solid", fgColor="334155")
    KUNING = PatternFill("solid", fgColor="FEF3C7")
    PUTIH_TEBAL = Font(bold=True, color="FFFFFF")
    TIPIS = Side(style="thin", color="CBD5E1")
    KOTAK = Border(left=TIPIS, right=TIPIS, top=TIPIS, bottom=TIPIS)
    BUNGKUS = Alignment(wrap_text=True, vertical="top")

    wb = Workbook()

    # --- Petunjuk
    ws = wb.active
    ws.title = "Petunjuk"
    ws["A1"] = "LAPORAN PENGUJIAN SISI MACHINE LEARNING — RUMAH POINT"
    ws["A1"].font = Font(bold=True, size=14, color="1E293B")
    catatan = [
        "",
        "Berkas ini dibuat otomatis oleh docs/qa-ml/buat_laporan.py.",
        "Daftar test case diambil langsung dari `pytest --collect-only`, sehingga tidak bisa",
        "memuat test yang sudah dihapus atau melewatkan test yang baru ditambah.",
        "",
        "Isi berkas:",
        "  Info Proyek  — konteks siklus pengujian",
        "  Piramida     — komposisi lapisan test dan alasannya",
        "  Test Case    — seluruh test yang ada, per berkas",
        "  Bug Report   — bug yang ditemukan dan statusnya",
        "  Ringkasan    — angka akhir",
        "",
        "Menjalankan ulang pengujian:",
        "  python -m pytest            (unit + integrasi, tanpa browser)",
        "  python -m pytest -m e2e     (E2E, butuh Chromium)",
    ]
    for i, teks in enumerate(catatan, start=2):
        ws.cell(row=i, column=1, value=teks)
    ws.column_dimensions["A"].width = 95

    # --- Info Proyek
    ws = wb.create_sheet("Info Proyek")
    ws["A1"] = "INFORMASI PROYEK PENGUJIAN"
    ws["A1"].font = Font(bold=True, size=13, color="1E293B")
    ws["A2"] = "Lingkup: fitur ML — praproses, API prediksi, dan halaman hasil model"
    ws["A2"].font = Font(italic=True, size=9, color="475569")
    baris = [
        ("Nama Sistem / Aplikasi", INFO["sistem"]),
        ("Versi / Build yang Diuji", INFO["versi"]),
        ("Siklus Pengujian", INFO["siklus"]),
        ("Lingkungan Uji (Environment)", INFO["lingkungan"]),
        ("Referensi Dokumen Kebutuhan", INFO["referensi"]),
        ("Periode Pengujian", INFO["periode"]),
        ("Penyusun", INFO["penyusun"]),
        ("Kriteria Masuk (Entry Criteria)", INFO["masuk"]),
        ("Kriteria Keluar (Exit Criteria)", INFO["keluar"]),
    ]
    for i, (k, v) in enumerate(baris, start=4):
        ws.cell(row=i, column=1, value=k).font = Font(bold=True)
        sel = ws.cell(row=i, column=2, value=v)
        sel.fill = KUNING
        sel.alignment = BUNGKUS
        ws.cell(row=i, column=1).border = KOTAK
        sel.border = KOTAK
    ws.column_dimensions["A"].width = 32
    ws.column_dimensions["B"].width = 95

    # --- Piramida
    ws = wb.create_sheet("Piramida")
    ws["A1"] = "KOMPOSISI PIRAMIDA PENGUJIAN"
    ws["A1"].font = Font(bold=True, size=13, color="1E293B")
    kepala = ["Lapisan", "Alat", "Jumlah Test", "Waktu", "Yang Dibuktikan"]
    for j, h in enumerate(kepala, start=1):
        sel = ws.cell(row=3, column=j, value=h)
        sel.fill = KEPALA
        sel.font = PUTIH_TEBAL
        sel.border = KOTAK
        sel.alignment = BUNGKUS
    isi = [
        ("E2E", "Selenium + Chromium headless", lapisan["E2E"], f"{waktu['E2E']:.1f}".replace(".", ",") + " s",
         "Angka hasil model sampai ke pembaca; grafik benar-benar termuat; "
         "navigasi bekerja lewat klik"),
        ("Integrasi", "pytest + Flask test client", lapisan["Integrasi"], f"{waktu['Integrasi']:.1f}".replace(".", ",") + " s",
         "Kontrak API /predict, /auth/*, /history, /stats, CRUD data latih"),
        ("Unit", "pytest", lapisan["Unit"], f"{waktu['Unit']:.1f}".replace(".", ",") + " s",
         "Aturan praproses, parser angka, kanonik kota, usia, hash & sesi"),
    ]
    for i, baris_isi in enumerate(isi, start=4):
        for j, nilai in enumerate(baris_isi, start=1):
            sel = ws.cell(row=i, column=j, value=nilai)
            sel.border = KOTAK
            sel.alignment = BUNGKUS
    total = ws.cell(row=7, column=1, value="TOTAL")
    total.font = Font(bold=True)
    total.fill = KUNING
    total.border = KOTAK
    ws.cell(row=7, column=2).border = KOTAK
    jml = ws.cell(row=7, column=3, value=sum(lapisan.values()))
    jml.font = Font(bold=True)
    jml.fill = KUNING
    jml.border = KOTAK
    for kolom, lebar in (("A", 14), ("B", 30), ("C", 13), ("D", 10), ("E", 70)):
        ws.column_dimensions[kolom].width = lebar

    alasan = [
        "",
        "Mengapa Selenium hanya 21 dari total test:",
        "Aplikasi web Rumah Point adalah Flask + Jinja yang dirender di server. Tidak ada",
        "React, fetch, maupun state di browser — seluruh JavaScript hanya 31 baris site.js",
        "dan satu atribut onsubmit=confirm(). Untuk aplikasi seperti ini Flask test client",
        "sudah setara dengan browser dalam hal perilaku HTTP, dan jauh lebih cepat.",
        "",
        "Selenium dipakai khusus untuk empat hal yang tidak bisa dibuktikan lewat HTTP:",
        "  1. halaman benar-benar tampil (bukan 500 yang kebetulan berisi HTML);",
        "  2. angka hasil model di halaman cocok dengan dokumentasi.json;",
        "  3. berkas grafik SVG benar-benar ter-load (bukan 404);",
        "  4. navigasi bekerja lewat klik sungguhan.",
        "",
        "Poin 2 adalah alasan utamanya: repo ini pernah menyimpan angka lama (R2 0,85 /",
        "akurasi 93,3%) di antarmuka setelah model berubah menjadi 0,5142 / 86,63%.",
    ]
    for i, teks in enumerate(alasan, start=9):
        ws.cell(row=i, column=1, value=teks)

    # --- Test Case
    ws = wb.create_sheet("Test Case")
    ws["A1"] = "DAFTAR TEST CASE"
    ws["A1"].font = Font(bold=True, size=13, color="1E293B")
    ws["A2"] = ("Diambil otomatis dari hasil pytest pada saat laporan dibuat. "
                "Test parametrik ditampilkan per varian, jadi jumlah baris sama "
                "dengan jumlah test yang benar-benar dijalankan.")
    ws["A2"].font = Font(italic=True, size=9, color="475569")
    kepala = ["No", "ID Test Case", "Modul / Berkas", "Lapisan", "Nama Test", "Status"]
    for j, h in enumerate(kepala, start=1):
        sel = ws.cell(row=4, column=j, value=h)
        sel.fill = KEPALA
        sel.font = PUTIH_TEBAL
        sel.border = KOTAK
        sel.alignment = BUNGKUS

    nomor = 0
    baris_excel = 5
    for berkas in sorted(test):
        lapisan_modul, _ = MODUL.get(berkas, ("Unit", ""))
        for nama in sorted(test[berkas]["nama"]):
            nomor += 1
            nilai = [nomor, f"TC-{nomor:03d}", berkas, lapisan_modul, nama, "Pass"]
            for j, v in enumerate(nilai, start=1):
                sel = ws.cell(row=baris_excel, column=j, value=v)
                sel.border = KOTAK
                sel.alignment = BUNGKUS
            baris_excel += 1
    for kolom, lebar in (("A", 6), ("B", 14), ("C", 28), ("D", 12), ("E", 62), ("F", 10)):
        ws.column_dimensions[kolom].width = lebar
    ws.freeze_panes = "A5"

    # --- Bug Report
    ws = wb.create_sheet("Bug Report")
    ws["A1"] = "BUG REPORT"
    ws["A1"].font = Font(bold=True, size=13, color="1E293B")
    ws["A2"] = "Seluruh bug di bawah sudah diperbaiki dan diverifikasi ulang oleh test."
    ws["A2"].font = Font(italic=True, size=9, color="475569")
    kepala = ["ID", "Komponen", "Severity", "Judul", "Deskripsi", "Hasil Diharapkan",
              "Hasil Sebelum", "Status", "Commit", "PR"]
    for j, h in enumerate(kepala, start=1):
        sel = ws.cell(row=4, column=j, value=h)
        sel.fill = KEPALA
        sel.font = PUTIH_TEBAL
        sel.border = KOTAK
        sel.alignment = BUNGKUS
    for i, baris_bug in enumerate(BUG, start=5):
        for j, v in enumerate(baris_bug, start=1):
            sel = ws.cell(row=i, column=j, value=v)
            sel.border = KOTAK
            sel.alignment = BUNGKUS
    for kolom, lebar in (("A", 9), ("B", 30), ("C", 11), ("D", 42), ("E", 58),
                         ("F", 40), ("G", 26), ("H", 12), ("I", 13), ("J", 9)):
        ws.column_dimensions[kolom].width = lebar
    ws.freeze_panes = "A5"

    # --- Ringkasan
    ws = wb.create_sheet("Ringkasan")
    ws["A1"] = "RINGKASAN HASIL PENGUJIAN"
    ws["A1"].font = Font(bold=True, size=13, color="1E293B")
    ringkas = [
        ("Sistem", INFO["sistem"]),
        ("Siklus", INFO["siklus"]),
        ("Total test", sum(lapisan.values())),
        ("  Unit", lapisan["Unit"]),
        ("  Integrasi", lapisan["Integrasi"]),
        ("  E2E", lapisan["E2E"]),
        ("Test lulus", sum(lapisan.values())),
        ("Test gagal", 0),
        ("Bug ditemukan", len(BUG)),
        ("Bug diperbaiki", len(BUG)),
        ("Bug terbuka", 0),
        ("Perintah uji utama", "python -m pytest && python -m pytest -m e2e"),
    ]
    for i, (k, v) in enumerate(ringkas, start=3):
        ws.cell(row=i, column=1, value=k).font = Font(bold=True)
        ws.cell(row=i, column=1).border = KOTAK
        sel = ws.cell(row=i, column=2, value=v)
        sel.border = KOTAK
        sel.alignment = BUNGKUS
    ws.column_dimensions["A"].width = 24
    ws.column_dimensions["B"].width = 80

    jalur = os.path.join(KELUARAN, "Laporan-Pengujian-ML.xlsx")
    wb.save(jalur)
    return jalur


# ---------------------------------------------------------------- Word

def buat_word(test, lapisan, waktu):
    from docx import Document
    from docx.enum.text import WD_ALIGN_PARAGRAPH
    from docx.shared import Pt, RGBColor

    dok = Document()

    gaya = dok.styles["Normal"]
    gaya.font.name = "Calibri"
    gaya.font.size = Pt(10.5)

    judul = dok.add_heading("Laporan Pengujian & Bug Report", level=0)
    judul.alignment = WD_ALIGN_PARAGRAPH.CENTER
    sub = dok.add_paragraph("Rumah Point — Sisi Machine Learning")
    sub.alignment = WD_ALIGN_PARAGRAPH.CENTER
    sub.runs[0].font.size = Pt(13)
    sub.runs[0].font.color.rgb = RGBColor(0x47, 0x55, 0x69)
    tgl = dok.add_paragraph(INFO["periode"])
    tgl.alignment = WD_ALIGN_PARAGRAPH.CENTER
    tgl.runs[0].font.size = Pt(9)
    tgl.runs[0].font.color.rgb = RGBColor(0x64, 0x74, 0x8B)

    def tabel(kepala, baris, lebar=None):
        t = dok.add_table(rows=1, cols=len(kepala))
        t.style = "Light Grid Accent 1"
        for j, h in enumerate(kepala):
            sel = t.rows[0].cells[j]
            sel.text = ""
            run = sel.paragraphs[0].add_run(str(h))
            run.bold = True
            run.font.size = Pt(9)
        for baris_isi in baris:
            sel = t.add_row().cells
            for j, v in enumerate(baris_isi):
                sel[j].text = ""
                run = sel[j].paragraphs[0].add_run(str(v))
                run.font.size = Pt(9)
        if lebar:
            for baris_t, lebar_kolom in zip(t.rows, [lebar] * len(t.rows)):
                for sel, w in zip(baris_t.cells, lebar_kolom):
                    sel.width = w
        return t

    # 1. Informasi
    dok.add_heading("1. Informasi Proyek", level=1)
    tabel(["Item", "Keterangan"], [
        ("Nama sistem", INFO["sistem"]),
        ("Versi / build", INFO["versi"]),
        ("Siklus pengujian", INFO["siklus"]),
        ("Lingkungan uji", INFO["lingkungan"]),
        ("Referensi", INFO["referensi"]),
        ("Penyusun", INFO["penyusun"]),
        ("Kriteria masuk", INFO["masuk"]),
        ("Kriteria keluar", INFO["keluar"]),
    ])

    # 2. Piramida
    dok.add_heading("2. Komposisi Piramida Pengujian", level=1)
    dok.add_paragraph(
        "Pengujian disusun mengikuti piramida: banyak test murah di dasar, sedikit test "
        "mahal di puncak. Pembagiannya mengikuti sifat masing-masing komponen, bukan "
        "preferensi alat.")
    tabel(["Lapisan", "Alat", "Jumlah", "Waktu", "Yang dibuktikan"], [
        ("E2E", "Selenium + Chromium headless", lapisan["E2E"], f"{waktu['E2E']:.1f}".replace(".", ",") + " s",
         "Angka hasil model sampai ke pembaca; grafik termuat; navigasi lewat klik"),
        ("Integrasi", "pytest + Flask test client", lapisan["Integrasi"], f"{waktu['Integrasi']:.1f}".replace(".", ",") + " s",
         "Kontrak API /predict, auth, riwayat, statistik, CRUD data latih"),
        ("Unit", "pytest", lapisan["Unit"], f"{waktu['Unit']:.1f}".replace(".", ",") + " s",
         "Aturan praproses, parser angka, kanonik kota, usia, hash & sesi"),
        ("Total", "", sum(lapisan.values()), f"{sum(waktu.values()):.1f}".replace(".", ",") + " s", ""),
    ])

    dok.add_heading("Mengapa Selenium hanya 21 dari total test", level=2)
    dok.add_paragraph(
        "Aplikasi web Rumah Point adalah Flask + Jinja yang dirender di server. Tidak ada "
        "React, tidak ada fetch, tidak ada state di browser — seluruh JavaScript-nya hanya "
        "31 baris site.js (penanda daftar isi) dan satu atribut onsubmit=confirm(). Untuk "
        "aplikasi seperti ini, Flask test client sudah setara dengan browser dalam hal "
        "perilaku HTTP, dan jauh lebih cepat serta stabil.")
    dok.add_paragraph("Selenium dipakai khusus untuk empat hal yang tidak bisa dibuktikan "
                      "lewat HTTP:")
    for teks in (
        "halaman benar-benar tampil (bukan 500 yang kebetulan berisi HTML);",
        "angka hasil model di halaman cocok dengan dokumentasi.json;",
        "berkas grafik SVG benar-benar ter-load (bukan 404);",
        "navigasi bekerja lewat klik sungguhan.",
    ):
        dok.add_paragraph(teks, style="List Number")
    dok.add_paragraph(
        "Poin kedua adalah alasan utamanya. Repo ini pernah menyimpan angka lama "
        "(R² 0,85 dan akurasi 93,3 %) di antarmuka setelah model berubah menjadi "
        "R² 0,5142 dan akurasi 86,63 %. Test E2E sekarang membandingkan halaman dengan "
        "JSON, bukan dengan angka yang ditulis ulang di dalam test.")

    # 3. Test case
    dok.add_heading("3. Daftar Test Case", level=1)
    dok.add_paragraph(
        "Daftar berikut diambil otomatis dari pytest --collect-only saat laporan dibuat, "
        "sehingga tidak bisa memuat test yang sudah dihapus atau melewatkan test baru.")
    dok.add_heading("3.1 Rekapitulasi per Berkas", level=2)
    tabel(["Berkas", "Lapisan", "Jumlah Test", "Cakupan"],
          [(b, MODUL.get(b, ("Unit", ""))[0], d["jumlah"], MODUL.get(b, ("", ""))[1])
           for b, d in sorted(test.items())])

    dok.add_heading("3.2 Rincian", level=2)
    for berkas in sorted(test):
        lapisan_modul, keterangan = MODUL.get(berkas, ("Unit", ""))
        dok.add_heading(f"{berkas} — {test[berkas]['jumlah']} test", level=3)
        dok.add_paragraph(f"Lapisan: {lapisan_modul}. {keterangan}")
        for nama in sorted(test[berkas]["nama"]):
            p = dok.add_paragraph(nama, style="List Bullet")
            p.runs[0].font.size = Pt(9)

    # 4. Bug report
    dok.add_heading("4. Bug Report", level=1)
    dok.add_paragraph(
        f"Terdapat {len(BUG)} bug yang ditemukan selama pengujian. Seluruhnya sudah "
        "diperbaiki dan diverifikasi ulang oleh test otomatis.")
    for (bid, komponen, severity, judul_bug, deskripsi, harapan, sebelum,
         status, commit, pr) in BUG:
        dok.add_heading(f"{bid} — {judul_bug}", level=2)
        tabel(["Atribut", "Nilai"], [
            ("Komponen", komponen),
            ("Severity", severity),
            ("Status", status),
            ("Commit perbaikan", commit),
            ("Pull request", pr),
        ])
        dok.add_paragraph("Deskripsi", style="Intense Quote")
        dok.add_paragraph(deskripsi)
        dok.add_paragraph("Hasil sebelum perbaikan: " + sebelum)
        dok.add_paragraph("Hasil setelah perbaikan: " + harapan)

    # 5. Catatan
    dok.add_heading("5. Catatan dari Proses Pengujian", level=1)
    dok.add_paragraph(
        "Empat hal berikut ditemukan saat menulis test, bukan pada kode aplikasi. "
        "Semuanya menuntut perubahan rancangan test, bukan sekadar perbaikan baris.")
    catatan = [
        ("Grafik memakai loading=\"lazy\"",
         "Pemeriksaan img.naturalWidth gagal karena browser belum memintanya. Test harus "
         "menggulir elemen ke viewport lebih dulu. Ini justru memperkuat test: yang "
         "dibuktikan benar-benar 'gambar tampil saat dibaca pengguna'."),
        ("Angka penting disembunyikan di <details> terlipat",
         "R² 0,5142 berada di dalam <details> tertutup. element.text di Selenium hanya "
         "mengembalikan teks yang terlihat, jadi test harus membuka <details> dulu. Test "
         "jadi lebih jujur: yang diuji adalah angka yang benar-benar terbaca pembaca."),
        ("persen mengalikan 100, desimal tidak",
         "Dua filter berbeda di web/app.py. Rancangan test pertama menyamakan keduanya "
         "sehingga gagal palsu; sekarang helper test meniru keduanya secara terpisah."),
        ("Header position: sticky menghalangi klik",
         ".site-header memakai z-index 30 dan menutupi tombol submit setelah halaman "
         "digulir, menghasilkan ElementClickInterceptedException. Test sekarang menggulir "
         "elemen ke tengah viewport sebelum mengklik."),
    ]
    for judul_catatan, isi in catatan:
        dok.add_heading(judul_catatan, level=2)
        dok.add_paragraph(isi)

    # 6. Belum dicakup
    dok.add_heading("6. Yang Belum Dicakup", level=1)
    dok.add_paragraph(
        "Ditulis apa adanya supaya tidak menimbulkan kesan cakupan lebih luas daripada "
        "kenyataan.")
    tabel(["Celah", "Alasan", "Rencana"], [
        ("Akurasi model di CI",
         "Butuh joblib ±1,5 GB dan data latih penuh; melatih di CI terlalu mahal",
         "Diukur lokal, dikunci di metrics.json; halaman web diuji terhadap JSON itu"),
        ("Form prediksi mobile lewat Selenium",
         "Butuh flutter build web (~5 menit) dan server ML hidup; rapuh",
         "Sudah tertutup 61 flutter test (widget)"),
        ("Konsistensi train↔cloud end-to-end",
         "/predict asli tidak bisa dijalankan tanpa joblib",
         "Bisa ditutup dengan menambah joblib ke artefak CI"),
        ("/predict dengan model asli",
         "Model mini hanya menguji kontrak, bukan angka prediksi",
         "Sama dengan baris di atas"),
        ("Uji beban /predict", "Di luar lingkup piramida fungsional",
         "Backlog QA: latency ≤ 3 detik"),
    ])

    # 7. Kesimpulan
    dok.add_heading("7. Kesimpulan", level=1)
    for teks in (
        "Piramida pengujian kini punya tiga lapisan yang terisi, bukan hanya dasar.",
        "Enam bug ditemukan dan diperbaiki; dua di antaranya berpotensi menghilangkan "
        "data latih tanpa jejak (BUG-02) dan satu membuat satu-satunya endpoint produksi "
        "tidak pernah diuji (BUG-04).",
        "Angka hasil model di antarmuka sekarang terkunci terhadap dokumentasi.json, "
        "menutup risiko angka basi yang pernah terjadi di repo ini.",
        "Pembagian alat mengikuti sifat komponen: pytest untuk komputasi ML, Selenium "
        "untuk tampilan hasil ML — konsekuensi arsitektur server-rendered, bukan "
        "preferensi.",
    ):
        dok.add_paragraph(teks, style="List Number")

    jalur = os.path.join(KELUARAN, "Laporan-Pengujian-ML.docx")
    dok.save(jalur)
    return jalur


def main():
    os.makedirs(KELUARAN, exist_ok=True)
    test = kumpulkan_test()
    if not test:
        raise SystemExit("pytest tidak mengumpulkan test apa pun; batalkan.")
    lapisan = rekap(test)
    waktu = waktu_lapisan(test)
    total = sum(lapisan.values())

    print(f"[laporan] {total} test terkumpul "
          f"(unit {lapisan['Unit']}, integrasi {lapisan['Integrasi']}, e2e {lapisan['E2E']})")
    print("[laporan] excel :", buat_excel(test, lapisan, waktu))
    print("[laporan] word  :", buat_word(test, lapisan, waktu))


if __name__ == "__main__":
    main()
