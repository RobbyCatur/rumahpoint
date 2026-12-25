# Deploy Rumah Point ke VPS NAT (Ubuntu + PM2)

Panduan menaruh dua layanan Flask di **VPS NAT** (tanpa IPv4 publik dedikasi) dan mengelolanya dengan **PM2**.

| Layanan | Port internal | Dipakai oleh | Isi |
|---------|---------------|--------------|-----|
| `cloud_ml` | **8081** | **Mobile langsung** (`ML_URL`) | model `.joblib` + `/predict`, `/recommend-budget`, `/health` |
| `web` | **8080** | admin/browser & (nanti) mobile | CRUD dataset, SQLite; nanti auth/riwayat |

Kalau hanya butuh fitur prediksi untuk demo, cukup deploy `cloud_ml` (lewati bagian web).
Asumsi: Ubuntu 22.04/24.04, akses `sudo`. RAM minimal 1 GB (disarankan 2 GB), disk ≥ 5 GB (model **± 84 MB kalau yang di-upload adalah model yang ter-commit di git**).
**VPS yang dipakai sekarang (terukur 29 Okt 2026): 2 vCPU · 4,0 GB RAM · 49 GB disk (bebas 36 GB)**,
dan kotak itu **dipakai bersama** aplikasi lain (`bot`, `spinwheel`, `web`) — lihat blok di bawah.
> **Hati-hati ukuran model (dcek 22 Okt 2026):** di laptop kerja, `cloud_ml/model/*.joblib` di disk **bukan**
> berkas yang sama dengan yang ada di repo — `price_regression.joblib` ± 1,0 GB dan
> `kategori_classifier.joblib` ± 496 MB (total ± 1,5 GB), sedangkan yang ter-commit hanya ± 84 MB. Jadi
> `rsync ./` di §4 ikut mengirim 1,5 GB (dan tiap worker Gunicorn memuat versi besar itu ke RAM — angka
> `-w 1` di §5 mengasumsikan 84 MB). Sebelum deploy, pastikan mana yang mau dipakai: `ls -l cloud_ml/model/`,
> lalu bandingkan dengan `git checkout -- cloud_ml/model/` kalau yang diinginkan versi repo. Aturan repo yang
> sama berlaku: **jangan `git add -A`** di direktori itu.

> **Setup aktual (terverifikasi 21 Sep 2026)** — VPS NAT Ubuntu 24.04 (Proxmox, 4 GB RAM), hanya port SSH eksternal 25322→22 yang di-forward; akses publik via **Cloudflare Tunnel** (named tunnel remote-managed, token di `/etc/cloudflared/token`):
> - Cloud ML: **https://ml.soraven.web.id** → `localhost:8081` — `/health` 200, `/predict` 200 (latensi ± 0,6 dtk), validasi field → 400 ✓
> - Web: **https://rumahpoint.soraven.web.id** → `localhost:8080` — landing `/` publik; CRUD `//admin` + `/api/properti` **dilindungi login** (password via `ADMIN_PASSWORD` env, inline `env:` di `ecosystem.config.js` — **`env_file` tidak didukung PM2 7.0.3**, jangan pakai itu); uji: tanpa sesi → 302/401, login salah → 401, login benar → 302, CRUD → 200, logout → sesi mati ✓
> - PM2 7.0.3 via nvm (node v24) — app `rumahpoint-cloud` (1 worker) + `rumahpoint-web` (2 worker), `pm2 save` + unit `pm2-root` aktif; venv `/opt/rumahpoint/.venv` (pinned versi).
> - Login SSH dari mesin kerja pakai key — **endpoint berlaku 29 Okt 2026: `ssh -p 46322 root@143.20.199.50`**
>   (hostname `robbycatur`). Endpoint lama `108.181.4.225:25322` sudah tidak dipakai.
>
> **Kondisi terverifikasi 29 Okt 2026** (rincian: `docs/RENCANA-DOKUMENTASI-MODEL-DI-WEB.md` §2):
> - RAM 4,0 Gi + **swap 2,0 Gi**. **Diukur ulang 29 Okt 2026:** 781 MB terpakai / 3,3 Gi tersedia,
>   dengan swap **2,0 Gi penuh** — sebabnya model 1,5 GB sedang ter-swap keluar (`rumahpoint-cloud`
>   terbaca hanya 8,7 MB RSS). Setelah `pm2 restart`, 2,6 Gi terpakai dan swap turun ke 175 MB.
>   Jadi kapasitas **cukup** untuk latih 2–3 GB; yang menahan bukan RAM, melainkan kotak dipakai
>   aplikasi lain (`bot`, `spinwheel`, `web`) → tetap **latih di laptop**. Data + artefak + sklearn
>   **identik** dengan mesin kerja
>   (md5 isi DB `fbc0d272…`, sha256 joblib `467f9e9e…` / `09110322…`, sklearn 1.9.0 di keduanya) →
>   latih di laptop, unggah artefaknya.
> - ~~Kode cloud tertinggal~~ → **selesai 29 Okt 2026** (lihat "Memperbarui kode di server" di bawah).
> - ~~`cloud_ml/model/cakupan_wilayah.json` belum ada~~ → **sudah diunggah 29 Okt 2026** (9.977 B,
>   sha256 `e3c2e17c…`, 403 entri / 118 aman).
> - `matplotlib` **tidak** terpasang di venv; `web/static/` belum ada. Artefak dokumentasi dibuat di
>   laptop sebagai SVG/JSON statis — jangan menambah pustaka ML ke venv web.
> - Versi venv: Python 3.12.3 · sklearn 1.9.0 · numpy 2.5.2 · pandas 3.0.5 · joblib 1.6.0.
>   Mesin kerja: Python 3.14.6 · sklearn 1.9.0 · numpy 2.4.6 · pandas 3.0.3 · joblib 1.5.3.

> **Penting — versi paket sebaiknya sama dengan mesin training** (model `joblib` sensitif versi):
> `scikit-learn==1.9.0`, `pandas==3.0.5`, `numpy==2.5.2`, `joblib==1.6.0`, `flask==3.1.3` (+`flask-cors`).
> **Kenyataan 29 Okt 2026:** yang **sama persis** hanya `scikit-learn` 1.9.0 (penentu utama
> kompatibilitas *pickle*). Mesin kerja memakai `numpy` 2.4.6, `pandas` 3.0.3, `joblib` 1.5.3,
> Python 3.14.6 — selisih minor. Selama pelatihan dilakukan di laptop, **catat versi itu** di
> provenance dokumentasi (`dokumentasi.json`) supaya bisa ditelusuri bila angka bergeser.

## 0. Pahami topologi NAT dulu

VPS NAT = VPS punya **IP privat** (10.x / 192.168.x / 100.64+) dan diakses lewat **IP publik bersama** provider, dengan **beberapa port eksternal yang di-forward** ke port internal VPS-mu.

```
Internet ──► IP publik bersama : PORT_EKSTERNAL ──► [NAT provider] ──► IP privat VPS : PORT_INTERNAL
```

Konsekuensi penting:
- **Aplikasi bind ke port INTERNAL** (mis. 8080/8081) di VPS.
- **Mobile/browser mengakses IP publik bersama + PORT EKSTERNAL** yang di-map ke port internal itu.
- Port SSH biasanya juga bukan 22, tapi port eksternal tertentu → `ssh -p PORT_SSH user@IP_PUBLIK`.
- Kalau provider **tidak memberi port forwarding sama sekali** (atau kamu ingin HTTPS) → pakai **Cloudflare Tunnel** (§6).

Contoh pemetaan (ganti sesuai panel provider-mu — angka ini hanya contoh):

| Fungsi | Port eksternal (publik) | Port internal (VPS) |
|--------|------------------------|---------------------|
| SSH | 10022 | 22 |
| Cloud ML | 10081 | 8081 |
| Web | 10080 | 8080 |

## 1. Cek kondisi VPS

```bash
ssh -p PORT_SSH user@IP_PUBLIK        # port SSH dari panel provider
sudo apt update && sudo apt upgrade -y
sudo apt install -y python3 python3-venv git
python3 --version                     # harus ≥ 3.11 (pandas 3.x butuh ≥3.11)

ip -4 addr                             # IP privat (10./192.168./100.64…) = benar VPS NAT
curl -s ifconfig.me                    # IP publik bersama (harus sama dengan yang di panel)
```

Dari **panel provider**, catat: port SSH + daftar **port mapping eksternal→internal** milikmu.

## 2. Ambil kode

Untuk instalasi baru, ambil kode dari repositori publik.

```bash
git clone https://github.com/RobbyCatur/rumahpoint.git /opt/rumahpoint
```

Jika server sudah menjalankan RumahPoint, ikuti langkah pembaruan di bagian 7. Jangan menyalin direktori kerja laptop beserta database, cadangan, atau konfigurasi lokal ke VPS.

## 3. Dependensi: Python venv + Node.js + PM2

```bash
cd /opt/rumahpoint
python3 -m venv .venv
. .venv/bin/activate
pip install --upgrade pip
pip install -r cloud_ml/requirements.txt -r web/requirements.txt gunicorn

# pin versi agar identik dengan mesin training:
pip install "scikit-learn==1.9.0" "pandas==3.0.5" "numpy==2.5.2" "joblib==1.6.0" "flask==3.1.3"
python -c "import sklearn; print(sklearn.__version__)"   # harus 1.9.0
deactivate

# PM2
sudo apt install -y nodejs npm
sudo npm install -g pm2
pm2 -v
```

## 4. Jalankan dengan PM2

Untuk instalasi baru tanpa data pengguna, ikuti [petunjuk inisialisasi database](../README.md#backend-web-di-terminal-pertama). Jalankan `seed.py` hanya saat mengisi database kosong dari CSV. Pasang artefak model hasil pelatihan dari laptop sebelum memulai Cloud ML.

Uji manual dulu (Ctrl+C setelah `Listening` muncul):

```bash
/opt/rumahpoint/.venv/bin/gunicorn --chdir /opt/rumahpoint/cloud_ml -w 1 -b 0.0.0.0:8081 app:app
# terminal lain:
curl -s http://127.0.0.1:8081/health
```

Buat file proses PM2 (satukan konfigurasi dua layanan):

```bash
tee /opt/rumahpoint/ecosystem.config.js > /dev/null <<'EOF'
module.exports = {
  apps: [
    {
      name: "rumahpoint-cloud",
      cwd: "/opt/rumahpoint/cloud_ml",
      script: "/opt/rumahpoint/.venv/bin/gunicorn",
      args: "-w 1 -b 0.0.0.0:8081 --timeout 60 app:app",
      interpreter: "none",
      // interpreter WAJIB "none": tanpa itu PM2 menjalankan gunicorn
      // sebagai skrip Node → SyntaxError + restart loop
      // -w 1: tiap worker memuat ± 84 MB model ke RAM
    },
    {
      name: "rumahpoint-web",
      cwd: "/opt/rumahpoint/web",
      script: "/opt/rumahpoint/.venv/bin/gunicorn",
      args: "-w 2 -b 0.0.0.0:8080 --timeout 30 app:app",
      interpreter: "none",
    },
  ],
};
EOF

cd /opt/rumahpoint && pm2 start ecosystem.config.js
pm2 status                 # kedua app harus online (↺ tidak bertambah)
pm2 save                   # simpan daftar proses

pm2 startup                # jalankan perintah 'sudo env PATH=...' yang dicetak pm2
pm2 save                   # ulangi setelah perintah startup dijalankan
```

**Catatan nvm**: bila pm2 dipasang lewat nvm, `pm2` hanya ada di PATH shell interaktif —
untuk skrip/SSH non-interaktif pakai path absolut, mis.
`/root/.nvm/versions/node/v24.19.0/bin/pm2`. (Unit systemd `pm2-root` tetap mengurus auto-start.)
Uji munculnya restart loop: kalau `pm2 status` menunjukkan angka ↺ terus bertambah + log berisi
`SyntaxError: Invalid or unexpected token` → `interpreter: "none"` belum ada (lihat config di atas).

Perintah harian:

```bash
pm2 status                          # status semua app
pm2 logs rumahpoint-cloud           # ikuti log (Ctrl+C keluar)
pm2 logs rumahpoint-cloud --lines 50
pm2 restart rumahpoint-cloud        # restart satu app
pm2 restart ecosystem.config.js     # restart semua
pm2 monit                           # monitor RAM/CPU interaktif
pm2 delete rumahpoint-web           # hentikan & hapus dari daftar
```

## 5. Buka akses lewat NAT

**Kasus A — provider me-forward port eksternal ke port internal bebas** (mis. `10081 → 8081`):
tidak perlu ubah apa pun di VPS. Cukup pastikan binding `0.0.0.0:8081` (sudah, lihat §4).

**Kasus B — provider hanya membuka port internal tertentu** (mis. hanya port 10000–10020 yang boleh dipakai internal, mapping 1:1):
edit port di `ecosystem.config.js` (mis. `-b 0.0.0.0:10081`) lalu `pm2 restart ecosystem.config.js`.

**Firewall**: di VPS NAT, penyaringan utama ada di sisi provider (NAT), jadi `ufw` biasanya tidak wajib. Kalau aktif, izinkan port internal:

```bash
sudo ufw allow OpenSSH
sudo ufw allow 8081/tcp
sudo ufw allow 8080/tcp
sudo ufw enable
```

Uji dari **laptop** (ganti sesuai mapping-mu):

```bash
curl -s http://IP_PUBLIK:PORT_EKST_ML/health     # contoh: http://103.x.x.x:10081/health
```

Arahkan mobile ke port eksternal:

```bash
flutter run  --dart-define=ML_URL=http://IP_PUBLIK:PORT_EKST_ML   # contoh :10081
flutter build apk --dart-define=ML_URL=http://IP_PUBLIK:PORT_EKST_ML
```

`adb reverse` **tidak dipakai** kalau server sudah di VPS. HTTP cleartext sudah diizinkan `AndroidManifest`.

## 6. Bila tidak ada port forwarding / ingin HTTPS: Cloudflare Tunnel

Melewati NAT sepenuhnya — tidak perlu buka port apa pun, dapat URL **HTTPS** (menghilangkan isu cleartext):

```bash
# instal cloudflared (Ubuntu/Debian .deb dari GitHub releases), lalu:
cloudflared tunnel --url http://127.0.0.1:8081
# → mencetak URL https://xxxx-xxxx.trycloudflare.com
```

- Mobile: `--dart-define=ML_URL=https://xxxx-xxxx.trycloudflare.com`
- Jalankan di terminal lain untuk web: `cloudflared tunnel --url http://127.0.0.1:8080`
- **Catatan**: URL *quick tunnel* **berubah setiap restart** — cukup untuk demo. Untuk URL permanen: buat *named tunnel* + domain sendiri (gratis, via akun Cloudflare), lalu jalankan via PM2 juga:
  ```bash
  pm2 start cloudflared --name tunnel-ml -- tunnel --url http://127.0.0.1:8081
  pm2 save
  ```
- Bila provider me-map port 80/443, alternatif nginx+certbot masih mungkin; tapi tunnel lebih simpel di VPS NAT.

## 7. Update & retrain di VPS

> **Jangan retrain di VPS ini tanpa mematikan `rumahpoint-cloud` lebih dulu.** Mesin hanya 2 vCPU /
> 4 GB, swap sudah penuh, dan dipakai aplikasi lain. Pelatihan RF 64 ribu baris (puncak 2–3 GB)
> berisiko OOM dan membuat `/predict` lambat. Jalur yang disarankan: **latih di laptop** (data,
> artefak, dan `sklearn` terbukti identik — bukti hash di blok §0), lalu unggah `model/*.joblib`,
> `meta.json`, `cakupan_wilayah.json`, dan artefak dokumentasi. Ingat juga: `seed.py` mengganti isi tabel
> properti dan menghapus entri `manual-web`. Langkah di bawah tetap berlaku bila VPS di-upgrade
> atau pelatihan memang harus di server pada jam sepi.

### Memperbarui kode di server

**Sejak 29 Okt 2026 git sudah bisa dipakai.** Kunci SSH ada di server dan `remote.origin.url` sudah
dialihkan ke `git@github.com:RobbyCatur/rumahpoint.git` (sebelumnya HTTPS tanpa kredensial, sehingga
`git fetch` gagal dengan `could not read Username`). Jalur normal kini:

**Pada pembaruan pertama yang mengeluarkan `database/properti.db` dari Git, hentikan penulisan dan amankan data sebelum pull.** Ikuti [langkah pembaruan instalasi lama](../README.md#memperbarui-instalasi-lama). Pastikan variabel `RP_DB` di terminal menunjuk ke database yang sama dengan layanan web. Simpan cadangan yang sudah diperiksa di luar repositori.

Tarik perubahan dengan `git fetch origin` lalu `git pull --ff-only` pada branch `main`. Pastikan database aktif tersedia, akun dan riwayat tetap lengkap, serta migrasi dan verifikasi berhasil sebelum menjalankan `pm2 restart rumahpoint-cloud rumahpoint-web`. Jangan menimpa data aktif jika Git melaporkan konflik.

**Cadangan bila git tidak tersedia** (dipakai 29 Okt 2026 sebelum kunci SSH aktif) — salin berkas, bukan `git pull`:

```bash
# (a) dari laptop — kirim HANYA berkas yang berubah.
#     JANGAN pernah menyertakan cloud_ml/model/*.joblib (1,5 GB, sudah benar di server).
tar --owner=0 --group=0 -czf - cloud_ml/app.py cloud_ml/model/cakupan_wilayah.json \
    ml/train.py ml/build_wilayah.py web/app.py dataset/audit_cakupan.py \
  | ssh -p 46322 root@143.20.199.50 \
      'rm -rf /tmp/rp-deploy && mkdir -p /tmp/rp-deploy && tar --no-same-owner -xzf - -C /tmp/rp-deploy'

# (b) di VPS — cadangkan, pasang, buktikan joblib tidak tersentuh
cd /opt/rumahpoint
B=/root/backup-rp-$(date +%Y%m%d-%H%M%S); mkdir -p "$B"
cp --parents cloud_ml/app.py ml/train.py web/app.py dataset/audit_cakupan.py "$B"/
stat -c "%n %s %Y" cloud_ml/model/*.joblib          # catat
install -m 644 /tmp/rp-deploy/cloud_ml/app.py cloud_ml/app.py
install -m 644 /tmp/rp-deploy/cloud_ml/model/cakupan_wilayah.json cloud_ml/model/cakupan_wilayah.json
install -m 644 /tmp/rp-deploy/ml/train.py ml/train.py
install -m 644 /tmp/rp-deploy/ml/build_wilayah.py ml/build_wilayah.py
install -m 644 /tmp/rp-deploy/web/app.py web/app.py
install -m 644 /tmp/rp-deploy/dataset/audit_cakupan.py dataset/audit_cakupan.py
stat -c "%n %s %Y" cloud_ml/model/*.joblib          # harus IDENTIK dengan catatan di atas
pm2 restart rumahpoint-cloud rumahpoint-web
```

> `--no-same-owner` wajib: `tar` di Windows menulis uid/gid mesin kerja dan ekstraksi di Linux gagal
> dengan `Cannot change ownership`.
>
> **Konsekuensi jalur cadangan:** working tree jadi **kotor** terhadap git. Bersihkan dengan
> `git checkout -- <berkas>` sebelum `git pull`. **Jangan** `git checkout -- cloud_ml/model/` dan
> **jangan** `git clean -fd` — di sana ada model 1,5 GB dan `.env`.
>
> **Jebakan joblib (terbukti 29 Okt 2026):** sejak joblib keluar dari index git (`121bf48`), `git pull`
> **menolak** dengan *"untracked working tree files would be removed by merge"*. Urutannya: geser dulu
> `mv cloud_ml/model/*.joblib /root/model-hold/`, `git pull --ff-only`, lalu kembalikan
> `mv /root/model-hold/*.joblib cloud_ml/model/`. `.gitignore` yang baru membuat berkas itu kembali
> tak terlihat di `git status`.
>
> Verifikasi setelah restart (model 1,5 GB perlu ±25 detik untuk dimuat):
> `curl -s localhost:8081/health` lalu `POST /predict` — respons harus memuat `cukup_data`, bukan `tier`.

### Retrain

```bash
# Latih di laptop dari data yang sudah diperbarui. Jangan jalankan seed ulang.
python ml/train.py
python ml/build_wilayah.py           # WAJIB: tulis cloud_ml/model/cakupan_wilayah.json
python ml/build_profil_kota.py       # tulis profil median kota untuk fitur budget
# Setelah artefak dipasang di VPS, mulai ulang rumahpoint-cloud di sana.
```

> **`build_wilayah.py` tidak boleh dilewat.** `cloud_ml/app.py` mengambil jumlah baris per wilayah
> dari `model/cakupan_wilayah.json`. Kalau file itu tidak ada, ia diam-diam jatuh ke nama mentah di
> `meta.json` — dan nama yang dikirim mobile ("Banyu Asin") beda dengan nama di DB ("Banyuasin"),
> sehingga API bisa bilang "data kurang" padahal form menandai wilayah itu aman. Tidak ada error;
> cuma salah label. Cek cepat setelah restart: `ls -l cloud_ml/model/cakupan_wilayah.json`.
>
> **Retrain di VPS tidak memperbaiki bendera di HP pengguna.** Skrip yang sama juga menulis
> `mobile/assets/data/wilayah.json`, tapi asset itu terkemas di dalam APK — jadi kalau jumlah
> wilayah aman berubah, **APK-nya harus di-build ulang dari laptop** lalu dibagikan ulang.
> Alternatif yang lebih rapi: training dilakukan di laptop, hasilnya (`model/*.joblib`, `meta.json`,
> `cakupan_wilayah.json`) yang di-upload ke VPS, lalu `pm2 restart`.

### Memperbarui fitur budget

**Verifikasi 9 Desember 2026:** layanan ML hidup, tetapi awalnya
`POST /recommend-budget` membalas 404 karena kode di VPS masih versi
`72b7970`. Pemeriksaan `/health` saja tidak membuktikan fitur baru sudah terpasang.
`cloud_ml/app.py` dan `cloud_ml/model/profil_kota.json` dari commit `16dc7ac`
kemudian dipasang dan `rumahpoint-cloud` di-restart. Database pengguna dan
artefak joblib yang berjalan tetap dipertahankan. Cadangan kode sebelumnya
beserta manifest sumber ada di
`/root/backups/rumahpoint/budget-20261208T234629Z/`.

Melalui `https://ml.soraven.web.id`, uji budget saja, detail sebagian, detail
lengkap, dan `/predict` semuanya membalas 200. Spesifikasi yang sama juga
menghasilkan harga yang sama saat budget diubah. Checkout Git VPS masih di
`72b7970` dengan dua berkas ML tersebut diperbarui secara terbatas; periksa
diff dan cadangkan database produksi sebelum pembaruan repo menyeluruh.
Backend web belum diperbarui karena Google OAuth dan SMTP belum dikonfigurasi.

> **Status 10 Des 2026:** superseded. VPS sudah di-`pull` penuh ke `55c9e08` (main,
> berisi PR #33 rombakan panel admin + PR #34 sinkronisasi akun), `migrate.py --verify`
> lulus (013 ada, admin aktif, DB utuh), SMTP (Resend) + `GOOGLE_CLIENT_ID` sudah diset
> di `ecosystem.config.js` PM2, dan `pm2 restart rumahpoint-web rumahpoint-cloud` normal —
> seluruh rute admin membalas 200 dan akun Google nyata + riwayat prediksi tersimpan.
> Catatan di atas (9 Des) dipertahankan sebagai jejak, bukan kondisi kini.

Bangun profil kota di laptop dari DB yang dipakai untuk pembaruan model.

```bash
python ml/build_profil_kota.py --cek
python ml/build_profil_kota.py
python -m pytest cloud_ml/test_budget_api.py -q
```

Uji endpoint di atas memakai model pengganti deterministik. Dependensinya Flask, flask-cors,
NumPy, pandas, joblib, dan pytest. Uji dengan model asli memerlukan
`cloud_ml/model/price_regression.joblib` serta `cloud_ml/model/kategori_classifier.joblib`
yang kompatibel dengan `meta.json` dan pustaka runtime.

Saat memperbarui server, sertakan `cloud_ml/app.py` dan
`cloud_ml/model/profil_kota.json`, lalu restart `rumahpoint-cloud`.
Profil menyimpan median spesifikasi serta pemetaan nama kota yang dikenali model.
Jika profil tidak tersedia, API memakai median global untuk melengkapi isian kosong.
Pada pembaruan model, kirim juga pasangan joblib, `meta.json`, dan
`cakupan_wilayah.json` yang sesuai.

Jalankan dua permintaan berikut setelah restart untuk memeriksa model yang melayani API.

```bash
curl -sS -X POST http://127.0.0.1:8081/recommend-budget \
  -H 'Content-Type: application/json' \
  -d '{"budget":500000000,"lokasi":"Bekasi"}'
curl -sS -X POST http://127.0.0.1:8081/recommend-budget \
  -H 'Content-Type: application/json' \
  -d '{"budget":500000000,"lokasi":"Bekasi","luas_m2":100,"jumlah_kamar":5,"jumlah_kamar_mandi":3}'
```

Permintaan pertama menghasilkan `mode="rekomendasi"` dengan satu hingga tiga `opsi`.
Permintaan kedua menghasilkan `mode="tepat"` dan `prediksi`, dengan luas 100 m²,
lima kamar tidur, serta tiga kamar mandi tetap tercantum pada `spesifikasi`.
`selisih` dihitung dari harga rupiah yang dikembalikan dikurangi budget.
Nilai positif menunjukkan kekurangan budget, nilai negatif menunjukkan sisa budget,
dan `selisih_persen` memakai budget sebagai pembagi.
Status deploy dan hasil model asli perlu dicatat setelah pemeriksaan ini dijalankan.

Sesudah restart, beri waktu hingga dua menit untuk kesiapan model besar sebelum
menyatakan pembaruan gagal. Ulangi pemeriksaan kesehatan selama proses memuat,
lalu uji `POST /recommend-budget` melalui localhost **dan** domain publik.
Respons 404/405 berarti rute fitur belum tersedia; 5xx berarti gangguan layanan;
timeout berarti permintaan belum selesai. Ketiganya perlu dibedakan dari
kegagalan koneksi perangkat.

## 8. Checklist verifikasi

Di **VPS**:

```bash
pm2 status                                     # kedua app online
curl -s http://127.0.0.1:8081/health           # {"status":"ok",...}
```

Dari **laptop** (ganti `IP_PUBLIK`/`PORT_EKST_*`):

```bash
curl -s http://IP_PUBLIK:PORT_EKST_ML/health
curl -s -X POST http://IP_PUBLIK:PORT_EKST_ML/predict \
  -H "Content-Type: application/json" \
  -d '{"luas_m2":120,"jumlah_kamar":3,"jumlah_kamar_mandi":2,"usia_bangunan":5,"lokasi":"Depok"}'
# → estimasi harga, kategori, confidence, rentang

curl -s -X POST http://IP_PUBLIK:PORT_EKST_ML/predict \
  -H "Content-Type: application/json" -d '{"luas_m2":120}'
# → 400 {"error":"field hilang",...} (uji validasi)

curl -s -o /dev/null -w "%{http_code}\n" http://IP_PUBLIK:PORT_EKST_WEB/    # → 200
curl -s http://IP_PUBLIK:PORT_EKST_WEB/api/properti | head -c 200
```

- [ ] `pm2 status` → online, dan **tetap online setelah reboot VPS** (uji `sudo reboot`)
- [ ] `/health` dari luar VPS → `ok`
- [ ] `/predict` (dengan & tanpa `luas_bangunan`, `lokasi:"Jak. Utara"`) → hasil wajar
- [ ] Request field kurang → **400** (bukan 500)
- [ ] Web `/` → 200 dan `/api/properti` → JSON
- [ ] **Dari HP (data seluler)**: buka `http://IP_PUBLIK:PORT_EKST_ML/health` di browser
- [ ] `flutter run --dart-define=ML_URL=http://IP_PUBLIK:PORT_EKST_ML` → prediksi tampil
- [ ] `pm2 logs` bersih dari traceback

## 9. Troubleshooting

| Gejala | Penyebab umum | Solusi |
|--------|---------------|--------|
| `curl 127.0.0.1:8081` OK, tapi dari luar gagal | Mapping NAT belum dibuat / port eksternal salah / port internal beda | Cek panel provider; sesuaikan §5 Kasus A/B |
| SSH ditolak | Port SSH bukan 22 di VPS NAT | `ssh -p PORT_SSH user@IP_PUBLIK` |
| Dari luar dapat respons aplikik **lain** | Port eksternal itu milik tenant lain / salah port | Periksa ulang daftar port di panel |
| App `errored` di `pm2 status` | Gunicorn/venv path salah, atau crash saat load model | `pm2 logs rumahpoint-cloud`; pastikan pakai `/opt/rumahpoint/.venv/bin/gunicorn` |
| PM2 hilang setelah reboot | Lupa `pm2 save` / perintah `pm2 startup` belum dijalankan | Ulangi keduanya (§4) |
| Warning/error load `.joblib` | Versi scikit-learn beda | Pin `scikit-learn==1.9.0` (§3) |
| 500 di `/predict` | Payload tidak lengkap | Harusnya 400 — cek log; bandingkan §8 |
| Web: *readonly database* | User proses tak punya izin tulis | `sudo chown -R $USER /opt/rumahpoint/database` |
| OOM / restart loop (RAM 1 GB) | Model ± 84 MB × worker | Tetap `-w 1` untuk cloud; tambah swap 2 GB |
| Model lama dipakai setelah retrain | Proses belum restart | `pm2 restart rumahpoint-cloud` |
| URL tunnel berubah tiap restart | *Quick tunnel* memang sementara | Pakai *named tunnel* + domain (§6) |

## 10. Catatan keamanan

- Simpan `JWT_SECRET`, `SECRET_KEY`, dan `ADMIN_PASSWORD` **di luar repo**, lalu inject via PM2:
  ```js
  // di ecosystem.config.js, per app:
  env: { JWT_SECRET: "...", SECRET_KEY: "...", ADMIN_PASSWORD: "...",
         RP_COOKIE_SECURE: "1" },
  ```
  (`env_file` TIDAK didukung PM2 7.0.3 — gunakan `env:` inline; file config sudah `chmod 600`.) Jangan commit. Jika instalasi lama masih memakai sandi bawaan, jalankan `python database/auth.py ganti-sandi EMAIL_ADMIN` dengan alamat admin yang sesuai. Bootstrap tidak mengganti sandi yang sudah tersimpan.
- Panel admin/login wajib lewat **HTTPS** (Cloudflare Tunnel §6), bukan HTTP port NAT.
- **Rate-limit** login/register/refresh sudah diimplementasi di DB (`percobaan_auth`, migrasi 011), bukan limiter per-worker; respons 429 membawa `Retry-After`. IP asli dibaca dari `CF-Connecting-IP` (remote_addr di balik cloudflared selalu 127.0.0.1).
- Backup DB harian + buang refresh token kedaluarsa. Tambahkan ke crontab:
  ```cron
  30 2 * * * cd /opt/rumahpoint && python database/backup.py --keep 7 >> /opt/rumahpoint/log/backup.log 2>&1
  35 2 * * * cd /opt/rumahpoint && python database/auth.py bersihkan-token >> /opt/rumahpoint/log/auth-cleanup.log 2>&1
  ```
  `backup.py` memakai SQLite backup API (konsisten walau WAL aktif) dan menyimpan ke `backups/` (gitignored).
- CORS dibuka hanya untuk `/auth/*`, `/history`, `/account/*`, `/stats`. Cookie panel memakai `HttpOnly` + `SameSite=Lax` + `Secure` saat `RP_COOKIE_SECURE=1`.
- **Email kode & Google Sign-In (migrasi 012).** Register dan lupa sandi mengirim kode 6 digit lewat SMTP; `/auth/google` memverifikasi ID token Google. Tambahkan ke `env:` PM2 `rumahpoint-web`:
  ```js
  RP_MAIL_MODE: "smtp",
  SMTP_HOST: "smtp.penyedia-email.com",
  SMTP_PORT: "587",                 // 465 memakai SMTP_SSL otomatis
  SMTP_USER: "no-reply@soraven.web.id",
  SMTP_PASSWORD: "...",
  MAIL_FROM: "Rumah Point <no-reply@soraven.web.id>",
  MAIL_REPLY_TO: "dukungan@soraven.web.id",
  GOOGLE_CLIENT_ID: "xxxx.apps.googleusercontent.com",  // Web OAuth client
  ```
  - `RP_MAIL_MODE=console` hanya untuk laptop; di VPS kode akan tercetak ke log PM2. Biarkan `smtp`.
  - Domain pengirim harus punya **SPF + DKIM** (dan DMARC) di Cloudflare agar email tidak masuk spam. VPS harus bisa keluar ke port 587/465; penyedia seperti Brevo/Resend/SendGrid lebih aman daripada mengirim langsung dari IP VPS.
  - Google Cloud: buat **OAuth client Web** (nilai untuk `GOOGLE_CLIENT_ID`) dan **OAuth client Android** (package `rumahpoint.soraven.web.id` + SHA-1 keystore). ID token Android harus ber-audience **Web client ID**; server tidak memakai client secret.
  - Build mobile: `flutter build apk --dart-define=GOOGLE_SERVER_CLIENT_ID=<web-client-id>`. Tanpa `--dart-define` tombol Google menampilkan pesan "belum dikonfigurasi" (bukan crash).
  - Setelah `git pull`: `pip install -r web/requirements.txt` (menambah `google-auth`), `python database/migrate.py`, lalu `pm2 restart rumahpoint-web`. Migrasi 012 menandai akun lama `email_verified_at = created_at` supaya pengguna lama tidak terkunci.
