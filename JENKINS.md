# CI/CD Jenkins — ABL Microservices

Dokumentasi setup dan operasional pipeline Jenkins untuk 8 Spring Boot service.
Jenkins berjalan sebagai Windows Service di host (bukan container), deployment memakai Docker Desktop.

---

## 1. Ringkasan alur

```
push ke GitHub
      |
      v
GitHub Webhook  ──>  cloudflared (tunnel publik)  ──>  Jenkins :1234
                                                            |
                        Checkout > Tool check > Build > [Test] > Docker image
                                                            |
                        Deploy (docker compose up --no-build --no-deps)
                                                            |
                        Health check (/actuator/health)
                                                            |
                        Post: junit + docker logs saat gagal + cleanWs
```

Yang **tidak** diubah pipeline ini:

- `docker-compose.yml` maupun `docker-compose2.yml`
- kode Java, `pom.xml`, `application*.properties`, `Dockerfile`
- volume, data, image lain, container lain
- MySQL dan RabbitMQ (harus hidup sendiri di host)

---

## 2. Matriks service

| Service | Repo | Jenkins job | Image yang dibangun | Port | Health |
|---|---|---|---|---|---|
| eureka | `ABL_2411081004_EUREKA` | `abl-eureka` | `abl_project-copy-eureka-service` | 8761 | `GET /` → 200 |
| gateway | `ABL_2411081004_GATEWAY` | `abl-gateway` | `abl_project-copy-api-gateway` | 9001 | `/actuator/health` → 200 |
| auth | `ABL_2411081004_AUTH` | `abl-auth` | `abl_project-copy-auth-service` | 8084 | `/actuator/health` → **200 atau 401** |
| produk | `ABL_2411081004` | `abl-produk` | `abl_project-copy-produk-service` | 8081 | `/actuator/health` → 200 |
| pelanggan | `ABL_2411081004_PELANGGAN` | `abl-pelanggan` | `abl_project-copy-pelanggan-service` | 8082 | `/actuator/health` → 200 |
| order | `ABL_2411081004_ORDER` | `abl-order` | `abl_project-copy-order-service` | 8083 | `/actuator/health` → 200 |
| order-read | `ORDER_READ` | `abl-order-read` | `abl_project-copy-order-read-service` | 8088 | `/actuator/health` → 200 |
| mail | `ABL_2411081004_MAIL` | `abl-mail` | `abl_project-copy-mail-service` | 8087 | `/actuator/health` → 200 |

Catatan penting:

- Nama image mengikuti nama folder project: `D:\ABL\abl_project - Copy` → prefix `abl_project-copy`.
  Jika folder di-rename, semua tag image berubah dan pipeline harus disesuaikan.
- `auth` membalas **401** karena memakai `spring-boot-starter-security` default, jadi 401 diterima sebagai "aplikasi hidup".
- `eureka` tidak punya Actuator, jadi health check memakai halaman `/`.

---

## 3. Prasyarat (sudah terverifikasi di mesin ini)

| Komponen | Nilai |
|---|---|
| Jenkins | Windows Service `Jenkins`, akun `LocalSystem`, port **1234** |
| JENKINS_HOME | `C:\ProgramData\Jenkins\.jenkins` |
| Git | `C:\Program Files\Git\cmd` (di PATH mesin) |
| Docker CLI | `C:\Program Files\Docker\Docker\resources\bin` (di PATH mesin) |
| JDK project | `C:\Program Files\Java\jdk-17` |
| Maven | tidak global — memakai `mvnw.cmd` tiap repo |
| cloudflared | `C:\Program Files (x86)\cloudflared\cloudflared.exe` v2026.10.0 |
| Plugin Jenkins | `git`, `github`, `github-branch-source`, `workflow-*`, `credentials`, `credentials-binding`, `junit`, `ws-cleanup` |

Plugin Docker **tidak** terpasang, dan memang tidak diperlukan: pipeline memanggil `docker` lewat `bat` dan `powershell`.

---

## 4. Langkah 1 — Personal Access Token GitHub

1. GitHub → **Settings → Developer settings → Personal access tokens**.
2. Buat token (classic) dengan scope:
   - `repo` (wajib, untuk clone repo privat/publik)
   - `admin:repo_hook` (opsional, hanya jika ingin Jenkins mengelola webhook)
3. Jenkins → **Manage Jenkins → Credentials → System → Global credentials → Add Credentials**:

| Field | Isi |
|---|---|
| Kind | Username with password |
| Scope | Global |
| Username | `AnggaaIs` |
| Password | *token PAT* |
| ID | `github-pat-angga` |
| Description | GitHub PAT untuk pipeline ABL |

ID `github-pat-angga` dipakai di konfigurasi job. Jika memakai ID lain, sesuaikan.

---

## 5. Langkah 2 — Membuat 8 job

Untuk **setiap** service di tabel bagian 2:

1. Jenkins → **New Item** → nama: `abl-<service>` → pilih **Pipeline** → OK.
2. Bagian **Pipeline**:
   - Definition: **Pipeline script from SCM**
   - SCM: **Git**
   - Repository URL: `https://github.com/AnggaaIs/<repo>.git`
     (contoh: `https://github.com/AnggaaIs/ABL_2411081004.git` untuk produk)
   - Credentials: `github-pat-angga`
   - Branch Specifier: `*/main`
   - Script Path: `Jenkinsfile`
3. Bagian **Build Triggers**: centang **GitHub hook trigger for GITScm polling**.
4. (Opsional, cadangan bila tunnel mati) centang **Poll SCM** dengan jadwal `H/5 * * * *`.
5. Simpan.

---

## 6. Langkah 3 — Tunnel cloudflared

Jenkins hanya mendengarkan di localhost, jadi GitHub perlu alamat publik.

```powershell
cloudflared tunnel --url http://localhost:1234
```

Contoh keluaran:

```
Your quick Tunnel has been created! Visit it at:
https://kata-acak-kata-acak.trycloudflare.com
```

Aturan pemakaian:

- Proses ini **harus tetap berjalan** selama webhook dipakai. Tutup jendela = webhook mati.
- URL quick tunnel **berubah setiap cloudflared dijalankan ulang**. Setiap kali berubah, webhook di 8 repo harus diperbarui.
- Untuk URL tetap, perlu named tunnel + domain sendiri (di luar cakupan dokumen ini).

---

## 7. Langkah 4 — Webhook di setiap repo GitHub

Ulangi untuk 8 repo. Repo → **Settings → Webhooks → Add webhook**:

| Field | Isi |
|---|---|
| Payload URL | `https://<url-tunnel>/github-webhook/` |
| Content type | `application/json` |
| Secret | kosongkan |
| SSL verification | Enable |
| Which events | **Just the push event** |
| Active | dicentang |

Slash di akhir `/github-webhook/` wajib. Tanpa itu GitHub menerima 404.

Cara cepat memastikan Jenkins menerima: setelah webhook ditambahkan, GitHub menampilkan **Recent Deliveries**; status harus `200`.

---

## 8. Langkah 5 — Uji pipeline

1. Buka job `abl-gateway` → **Build Now** (gateway tidak butuh MySQL).
2. Lihat tahapan di **Stage View**. Urutan normal:
   `Checkout → Tool check → Build → Docker image → Deploy → Health check`.
3. Bila sukses, cek container:
   ```powershell
   docker ps --filter "name=api-gateway"
   docker compose -f "D:\ABL\abl_project - Copy\docker-compose.yml" ps
   ```
4. Uji webhook: lakukan commit kecil di repo gateway lalu push. Build harus mulai sendiri dalam beberapa detik.

Service yang butuh MySQL/RabbitMQ (`auth`, `produk`, `pelanggan`, `order`, `order-read`, `mail`) akan gagal di **Health check** selama MySQL (3306) dan RabbitMQ (5672) mati. Itu perilaku benar, bukan bug pipeline.

---

## 9. Parameter build

Setiap Jenkinsfile punya dua parameter:

| Parameter | Default | Fungsi |
|---|---|---|
| `RUN_TESTS` | `false` | Jika `true`, menjalankan `mvnw test`. Butuh MySQL + RabbitMQ hidup karena test-nya `@SpringBootTest` penuh. |
| `SKIP_DEPLOY` | `false` | Jika `true`, hanya sampai pembuatan image. Container tidak disentuh. |

Trigger dari webhook selalu memakai nilai default (`RUN_TESTS=false`, `SKIP_DEPLOY=false`).
Untuk build manual dengan parameter: job → **Build with Parameters**.

---

## 10. Isi setiap tahap

| Stage | Perintah inti | Gagal bila |
|---|---|---|
| Checkout | `cleanWs()`, `checkout scm` | kredensial/URL repo salah |
| Tool check | `git --version`, `java -version`, `docker version` | Docker tidak bisa diakses akun service Jenkins |
| Build | `.\mvnw.cmd -B clean package -DskipTests` | kompilasi error |
| Test | `.\mvnw.cmd -B test` (opsional) | MySQL/Rabbit mati |
| Docker image | `docker build -t %IMAGE% .` | `target/*.jar` tidak ada |
| Deploy | `docker compose -f ... up -d --no-build --no-deps <svc>` | image tidak ditemukan |
| Health check | `docker exec <svc> curl ... /actuator/health` (maks 150 detik) | aplikasi tidak UP |
| Post | `junit`, `docker logs` saat gagal, `cleanWs()` | — |

`--no-deps` dipakai agar pipeline hanya menyentuh satu container, tidak menyalakan ulang eureka/logstash/elasticsearch.

---

## 11. Troubleshooting

| Gejala | Penyebab | Solusi |
|---|---|---|
| `docker: error during connect` | akun service Jenkins tidak bisa akses named pipe Docker Desktop | pastikan Docker Desktop berjalan; jalankan ulang service Jenkins; jika tetap gagal, ubah akun service ke user yang ada di grup `docker-users` |
| `Access denied` saat clone | PAT kedaluwarsa atau scope kurang | buat PAT baru, perbarui credential |
| Webhook `404` | URL bukan `/github-webhook/` | perbaiki payload URL |
| Webhook `502` | cloudflared mati / URL berubah | jalankan ulang, perbarui webhook |
| Health check gagal, log `Unable to determine Dialect` | MySQL mati | nyalakan MySQL (XAMPP), ulangi build |
| Health check gagal, log `Connection refused` ke RabbitMQ | RabbitMQ mati | nyalakan RabbitMQ |
| `auth` gagal padahal jalan | health dibatasi 200 | `auth` memang 401; pastikan `EXPECT_CODES='200,401'` |
| Build gagal `invalid target release` | JAVA_HOME menunjuk JDK salah | pastikan `JAVA_HOME=C:\Program Files\Java\jdk-17` |
| Container restart terus | `restart: on-failure` + dependency mati | cek `docker logs <container>`; nyalakan MySQL/Rabbit |
| Workspace penuh | jar lama menumpuk | `cleanWs()` sudah ada di awal dan akhir |

---

## 12. Batasan yang perlu diketahui

1. **Tidak ada test otomatis yang berjalan.** Satu-satunya test adalah `contextLoads` yang membutuhkan infra penuh. Aktifkan lewat parameter `RUN_TESTS` bila MySQL dan RabbitMQ sudah dianggap prasyarat CI.
2. **URL webhook tidak stabil** karena memakai quick tunnel.
3. **Riwayat image menumpuk.** Setiap build menimpa tag yang sama, sehingga tidak ada riwayat versi. Jika perlu, tambahkan tag berbasis `GIT_COMMIT` sebelum deploy.
4. **Deploy otomatis ke Docker lokal**, bukan ke server terpisah. Tidak ada environment staging.
5. **`.dockerignore` belum ada**, sehingga konteks build ikut mengirim `.git`. Menambahkannya akan mempercepat build (opsional, belum dilakukan agar tidak mengubah konfigurasi existing).
6. **Rollback** dilakukan dengan `git revert` lalu push; pipeline akan membangun ulang image dari commit tersebut.
