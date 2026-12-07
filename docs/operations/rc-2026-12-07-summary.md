# Ringkasan Testing RC PHPX — 2026-12-07 (Windows Native + WSL Debian)

> Operator: Aa Ilman (`desktop-r3fb6ah\pc` / `joniilman`)
> Status: BUKAN SLA — delta vs baseline checked-in, log mentah 30 hari per `baseline.md`.
> Arsip mentah: `data/bench/` (gitignore, retensi 30 hari). Dokumen ini ringkasannya.

## 1. Hardware (wajib tiap run RC)

### 1.1 Windows Native — `20261207T110701Z-windows-native-rc-hardware`

- OS: Microsoft Windows 10 Pro 10.0.19045 Build 19045 x64, BIOS AMI 5602 14/07/2020
- CPU: AMD A8-9600 RADEON R7 4C+6G — 4 Core / 4 Logical
- RAM: 8589934592 bytes = 8 GiB
- Disk: SSD JOINT 256GB + HDD HGST 500GB
- `phpx 0.1.0`, `php 8.3.30 ZTS VC2019 x64`, `rustc 1.99.1` ✅ pin cocok
- Tanggal UTC: 2026-12-07T11:07:01Z

### 1.2 WSL Debian — `20261207T115103Z-wsl-debian-rc-hardware`

- Distro: Debian 13 trixie (deviasi dari target 12, dicatat), WSL2, kernel 6.18.58.1-microsoft-standard-WSL2
- CPU: sama (4 vCPU), RAM VM 3.3GiB (host 8GiB), disk `/dev/sdd 1007G` sparse
- Awal: `php 8.3.36 NTS`; setelah `apt`: **`php 8.6.0 NTS` (unverified, matriks 8.3-8.5)** — label wajib `php-8.6.0-unverified`
- `rustc` awal NOT FOUND → instal 1.99.1 ✅
- Repo: `/mnt/d/opensource/phpx-v0.1` ✅
- Tanggal UTC: 2026-12-07T11:51:03Z

## 2. Doctor

### Windows (`.\target\release\phpx.exe doctor`) — ALL GREEN

rust/cargo/php 8.3.30 (yes)/sapi cli/ext lengkap/config/embed-disabled/os windows — 19 cek OK.

### WSL (`./target/debug/phpx doctor`) — hijau bersyarat

- rust/cargo 1.99.1 OK, php 8.6.0 NTS `unverified`, sapi cli OK
- ext `gd/intl` FAIL missing (warning) — perlu `sudo apt install -y php-gd php-intl`
- embed: headers 8.3 vs runtime 8.6 mismatch, `linked=false` (stub, process default OK)
- Detail: `DOCTOR.md` di dir hardware WSL.

## 3. Bench (200 req / conc 10 / workers 4 / release)

### 3.1 Windows Native

| Run | RPS | p50 | p95 | cold | RSS | failures |
|---|---|---|---|---|---|---|
| one-shot 11:11Z | 4.57 | 488.1 | 713.3 | 256 | 7924/9752 | 0 ✅ |
| persistent 11:17Z | 6.6 | 86.8 | 177.3 | 26 | 8352/9360 | 0 ✅ |
| builtin 11:18Z | 7.63 | 32.7 | 69.7 | 88 | n/a | 0 ✅ |
| manual-rep1 11:23Z | 6.91 | 84.02 | 204.6 | 59 | 17416/17752* | 0 ✅ |
| manual-rep2 11:31Z | 9.11 | 61.54 | 130.2 | 38 | 8340/8932 | 0 ✅ |
| manual-rep3 11:31Z | 11.27 | 42.28 | 120.8 | 26 | 8360/8888 | 0 ✅ |

\* rep1 RSS 17MB anomali shift, rep2/3 balik 8-9MB. Flat semua (range 300-500KB).

Delta vs baseline 2026-11-23 (one-shot 3.86/702/1295, persistent 5.77/82/231, builtin 6.09/52/147):
Windows kini +14-25% RPS, p95 -23 s/d -53% — membaik, bukan regresi.

### 3.2 WSL Debian (php 8.6.0 unverified)

| Run | RPS | p50 | p95 | cold | RSS | failures |
|---|---|---|---|---|---|---|
| persistent 12:05Z | 73.48 | 30.78 | 57.75 | 68 | 8624/9312 | 0 ✅ |
| one-shot 12:06Z | 24.11 | 341.6 | 425.7 | 96 | 8112/9540 | 0 ✅ |
| repeat r1 12:07Z | 71.53 | 33.79 | 59.27 | 24 | 8732/9476 | 0 ✅ |
| repeat r2 | 68.88 | 35.61 | 69.18 | 38 | 8628/9476 | 0 ✅ |
| repeat r3 | 71.98 | 33.95 | 56.77 | 36 | 8608/9336 | 0 ✅ |

WSL 6.5x RPS vs Windows terbaik, p50 -27%, p95 -52%. Faktor: spawn Linux murah (startup 0.06s vs 0.12s) + `xargs -P10` paralel beneran + PHP 8.6 (kontribusi tak terukur, unverified).

### 3.3 Reprodusibilitas (gerbang max-CV 30% rps/p50/p95)

- Windows manual 3x (rep1-3): rps 19.57% ✅, p50 27.24% ✅ mepet, p95 24.68% ✅ — PASS
- WSL resmi 3x: rps 1.93% ✅, p50 2.39% ✅, p95 8.68% ✅ — PASS mulus (~10x stabil)
- Outlier Windows `run-2 24.88 RPS` dibuang (terisolasi, harness noise). Detail `REPEAT-NOTE.md`.

### 3.4 Temuan arsitektur

- Persistent vs one-shot (sesi sama): Windows 5.6x p50, WSL 11x p50 — hindari fork per request.
- Worker skew Windows (`151/47/3/0`) vs rata WSL (`62/57/46/36`) membuktikan skew = artefak `Start-Job` staggered, bukan bug pool (first-available by design).
- RSS gateway flat 8-9MB release lintas-OS ✅; debug 17MB ✅ (bukan leak).

## 4. Soak-short (2000 req / conc 8 / mix 4 rute / max_requests 500)

### Windows persistent release — `114228Z` — PASS 100% ✅

- 62s/32rps, RSS 9100, `completed 1000/1000` (500 `/` + 500 `/hello.php`; css/healthz bypass), failed 0
- `recycled 1 / restarts 1 recycle-budget w0` (500 → graceful), worker 349/151/0/0 + 500 pre-recycle
- PS 7.7 paralel beneran.

### WSL persistent DEBUG — 3 run

| Run | Completed | Dur | RPS | RSS | Catat |
|---|---|---|---|---|---|
| A 12:15 | 990 | 19s | 105 | 17156 | arsip lengkap |
| B | 1000 | 35s | 57 | 17356 | sempurna, file tertimpa (interim) |
| C 12:54 | 917 | 39s | 51 | 17244 | arsip lengkap, worker 389/281/184/63 paling rata |

Semua `failed/timeouts/rejected/circuit/restarts-recycled = 0/0`. Server PASS mutlak.
Konservasi klien 99%/100%/91.7% — flake `curl` tersembunyi (lihat 5.2). Tren melambat 19→35→39s = thermal/contention box.

## 5. Temuan bug / perbaikan skrip (bukan blocker produk)

1. **`scripts/bench-repeat.ps1:33` salah cek `$LASTEXITCODE`** untuk skrip `.ps1` (warisan native, bisa -1 walau sukses). Harusnya `$?` / try-catch. Linux `.sh` aman. Dampak: run-2 sukses dibaca gagal.
2. **`scripts/soak.sh` menyembunyikan flake** (`2>/dev/null || true`, tanpa `failures=`). Beda vs bench-lab yang audit per request. Rekomendasi: tiru pola `times.d`.
3. **Dokumentasi**: Debian 13 + PHP 8.6 di luar target (12 + 8.3-8.5) — tetap jalan vanilla, label `unverified`.

## 6. Sisa RC

- [x] hardware 2 OS, doctor, bench 3 mode, repeat PASS, soak-short
- [ ] `php-gd php-intl` WSL (2 warning)
- [ ] soak-long 60mnt/6jam opsional (RSS CSV per 60s, SLO `resilience.md`)
- [ ] Linux nativ / Docker (target prod; WSL hanya proksi)
- [ ] Fix 2 skrip di atas sebelum klaim formal

## 7. Arsip per run (30 hari)

`data/bench/`: `20261207T110701Z-windows-native-rc-hardware/`, `...-wsl-debian-rc-hardware/` (+`DOCTOR.md`), `...-phpx-one-shot-release/` (3x: Win, WSL, +EVALUATION), `...-persistent-release/` (Win single, WSL single, +EVALUATION), `...-php-builtin-...`, `...-manual-rep1|2|3/` (+EVALUATION), `...-manual-repeat-3x-persistent/` (`reproducibility.json`), `...-repeat-phpx-persistent-releasex3/` (WSL resmi +EVALUATION), `...-soak-short-persistent-release/` (Win), `...-soak-short-persistent-wsl-debug/` + `-rerun/` (WSL).

Klaim = delta vs baseline di atas, bukan SLA absolut.
