# Hardware RC PHPX (interim: dev-box terkontrol + CI runner)

> Status: interim resmi. Dev-box Aa Ilman + GitHub runner dikunci sebagai
> hardware RC sampai hardware dedicated tersedia. Semua angka BUKAN SLA —
> klaim = delta vs baseline di hardware yang sama.

## 1. Kunaon dikonci

Angka bench ngan bisa dibandingkeun lamun hardware + bebanna sarua.
Bukti sesi 2026-12-07 (`rc-2026-12-07-summary.md`): repeat Windows CV nepi
27% + outlier 24,88 RPS, RSS ujug 2x, soak WSL 19s → 39s — noise lingkungan
(mesin panas, background load, harness `Start-Job` vs `xargs`), sanes regresi.
Floor rps/p95 absolut ngan sah di hardware stabil (`baseline.md`).

## 2. Hardware RC interim (dikunci)

### 2.1 Primer: dev-box Aa Ilman

| Item | Windows Native | WSL Debian |
|---|---|---|
| ID arsip | `20261207T110701Z-windows-native-rc-hardware` | `20261207T115103Z-wsl-debian-rc-hardware` |
| OS/kernel | Win10 Pro 19045 x64, BIOS AMI 5602 | Debian 13 trixie, kernel 6.18.58.1-microsoft-standard-WSL2 |
| CPU | AMD A8-9600 4C+6G, 4C/4T | vCPU sama 4x |
| RAM | 8 GiB host | 3,3 GiB VM (kunci via `.wslconfig` di bawah) |
| Disk | SSD JOINT 256GB + HDD HGST 500GB | vhdx sparse `/dev/sdd` 1007G |
| PHP | 8.3.30 ZTS (matriks ✅) | 8.6.0 NTS (panganyarna upstream — `apt` trixie narik 8.6, sanes anomali; di luar matriks 8.3–8.5 = `unverified`) + `gd`/`intl` missing |
| rustc/phpx | 1.99.1 / 0.1.0 | 1.99.1 / 0.1.0 (build WSL) |
| Status | **shared-controlled** (mesin harian + prosedur §4) | **shared-controlled** |

`.wslconfig` dikunci (`%USERPROFILE%\.wslconfig`):

```ini
[wsl2]
memory=4GB
processors=4
swap=1GB
```

### 2.2 Sekundér: GitHub Actions runner (reproduksibel publik)

- Image: `ubuntu-latest` (Azure, kernel 7.0.0-1020-azure pas run 2026-12-07),
  4 vCPU / 16 GiB, fresh tiap run, PHP 8.3.37 + MariaDB 11 + Redis 7 (service).
- Peran: rujukan reproducible + gerbang CI (`bench-lab 60/4 --max-failures 0`,
  `cargo test --workspace` incl. `p0d_wordpress` 13/13). Varians: noisy-neighbor
  Azure — CV di runner dicatet, sanes dihakimi absolut.
- Catetan: error DB `wp_woocommerce_attribute_taxonomies` pas aktivasi +
  warning MariaDB `io_uring`/Redis memory = noise lingkungan, sanes gagal tes.

## 3. Kunci workload (tidak berubah tanpa adendum)

- Bench: `200 req / conc 10 / workers 4 / release`, fixture `examples/vanilla-php /`
- Repeat: 3x config persis + gerbang `--max-cv-pct 30` (rps/p50/p95), `cold_ms` tanpa gate
- Soak-short: `2000 req / conc 8`, mix `/ + /hello.php + /style.css + /healthz`
- Pool: `completed + failed == ekspektasi` (pool 1000/2000; statis/healthz bypass pool)
- Profil: bench = release; soak CI = debug (RSS debug ~17MB vs release ~9MB, bandingkan seprofil)

## 4. Prosedur run (wajib, supaya dev-box sah jadi RC)

1. Tutup aplikasi berat; catat beban sisa (1 baris).
2. Cooldown 5 menit antar run; jeda 10 dtk antar repeat.
3. Bench langsung (`.\scripts\bench-lab.ps1` / `bash scripts/bench-lab.sh`), tong via `powershell -File` ganda.
4. Repeat 3x; outlier >3x median dibuang **dengan alasan tertulis**, bukan diam-diam.
5. Arsip 30 hari ke `data/bench/<UTC>-<backend>-<mode>-<profile>/`: `summary.json`,
   `times.txt`, `metrics.txt`, gateway log, `hardware.json`, tanggal + operator.
6. Klaim = delta vs run sebelumnya **di hardware + workload sama**.

## 5. Template catatan per run

```
Tanggal UTC / Operator:
Hardware ID (2.1/2.2):
Beban background:
Perintah persis:
Hasil (rps/p50/p95/cold/failures/RSS):
Delta vs baseline:
```

## 6. Jalan ke dedicated penuh (opsional, bila perlu floor absolut)

- Opsi A: mini PC / bekas headless Ubuntu LTS, khusus bench (paling stabil, murah sekali).
- Opsi B: cloud VM tipe tetap (4 vCPU/8GB, region+image sama, snapshot) — paling reproducible antar orang.
- Kriteria promosi: 3 sesi beda hari, CV rps/p50/p95 <15% tanpa buang outlier.

## 7. Rujukan

`baseline.md` (wajib catat), `performance.md` (repro, bukan SLA),
`soak.md` + `resilience.md` (SLO-1–SLO-4), `release-gates.md` (vonis RC),
`rc-2026-12-07-summary.md` (bukti sesi pengunci).
