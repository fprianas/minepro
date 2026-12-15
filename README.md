# MinePro

Aplikasi sosial media & jejaring profesional pekerja tambang (**Flutter** + **Go** + **PostgreSQL** + **Redis** + **RustFS S3**), dengan arsitektur yang siap diekspansi ke mode **MinePro Pro** (*self-hosted* di server perusahaan).

## Struktur Repository

- `backend/` — Backend REST API menggunakan Go (`gin`, `pgx/v5`, `minio-go/v7`, `go-redis/v9`, JWT) beserta auto-migration SQL di `backend/migrations/`.
- `deploy/` — Konfigurasi Docker Compose (`postgres`, `redis`, `minio` / RustFS S3-compatible, `api`, `caddy` HTTPS) dan skrip `deploy.sh` untuk VPS.
- `mobile/` — Aplikasi Flutter (`MineProApp`) yang terhubung ke API backend.

## Deploy Backend ke VPS (`202.10.34.10`) via Git + Docker

1. Di workstation ini, push kode ke GitHub (`https://github.com/fprianas/minepro.git`).
2. Di server Ubuntu (`192.168.100.127`):
   ```bash
   git clone https://github.com/fprianas/minepro.git
   cd minepro/deploy
   cp .env.example .env
   # Edit .env (wajib ganti JWT_SECRET, POSTGRES_PASSWORD, MINIO_SECRET_KEY)
   nano .env
   docker compose up -d --build
   ```
3. Untuk update selanjutnya di server:
   ```bash
   ./deploy/deploy.sh
   ```
4. Cek health endpoint:
   ```bash
   curl https://api.minepro.cloud/health
   ```

## Endpoint API Utama (`/api/v1`)

- `GET /health` — Status API, PostgreSQL, Redis, dan MinIO.
- `POST /api/v1/auth/register` — Registrasi akun pekerja tambang (mengirim OTP 6 digit via Brevo jika `BREVO_API_KEY` diisi).
- `POST /api/v1/auth/verify-email` — Verifikasi kode OTP 6 digit & terbitkan JWT.
- `POST /api/v1/auth/resend-verification` — Kirim ulang kode OTP verifikasi (cooldown 60 detik).
- `POST /api/v1/auth/login` — Login via email/username + password.
- `GET /api/v1/auth/me` — Profil pengguna aktif (Bearer JWT).
- `GET /api/v1/users/search?q=...` — Cari pekerja berdasarkan nama, jabatan, perusahaan, atau site.
- `GET /api/v1/users/:username` — Profil publik pekerja.
- `PATCH /api/v1/users/me` — Update profil tambang & sertifikasi.
- `POST|DELETE /api/v1/users/:id/follow` — Follow / unfollow pekerja.
- `GET /api/v1/friends/suggestions` — Suggest Friend (rekomendasi teman tambang).
- `GET /api/v1/friends` — Daftar teman yang sudah disetujui.
- `GET /api/v1/friends/requests` — Daftar permintaan pertemanan masuk & terkirim.
- `POST /api/v1/friends/request/:userId` — Kirim permintaan pertemanan.
- `POST /api/v1/friends/requests/:userId/accept|decline` — Setujui / tolak permintaan pertemanan.
- `DELETE /api/v1/friends/:userId` — Hapus teman / batalkan permintaan.
- `POST /api/v1/media/upload` — Upload foto (`jpg/jpeg/png/webp`) ke RustFS S3.
- `GET /api/v1/posts` — Feed (`feed=friends` default menampilkan post pribadi & teman yang disetujui; `feed=all` untuk post publik).
- `POST /api/v1/posts` — Buat postingan baru.
- `GET|DELETE /api/v1/posts/:id` — Detail / hapus postingan.
- `POST|DELETE /api/v1/posts/:id/like` — Like / unlike postingan.
- `POST|DELETE /api/v1/posts/:id/bookmark` & `GET /api/v1/bookmarks` — Simpan postingan.
- `GET|POST /api/v1/posts/:id/comments` — Daftar & tambah komentar.
- `GET /api/v1/ws` — WebSocket real-time untuk pesan chat & status terbaca.
- `GET /api/v1/chats` — Daftar percakapan (khusus teman yang disetujui) + jumlah belum dibaca.
- `GET|POST /api/v1/chats/:friendId/messages` — Riwayat & kirim pesan chat (khusus teman).
- `POST /api/v1/chats/:friendId/read` — Tandai pesan sudah dibaca (centang biru).
- `POST|DELETE /api/v1/notifications/tokens` — Registrasi / hapus token FCM perangkat.

## Menjalankan Aplikasi Flutter (`mobile/`)

```bash
cd mobile
flutter pub get
flutter run
```

Secara default `ApiConfig.baseUrl` mengarah ke `https://api.minepro.cloud/api/v1`. Untuk menggantinya saat run/build:
```bash
flutter run --dart-define=API_BASE_URL=http://IP_ATAU_DOMAIN:8080/api/v1
```
