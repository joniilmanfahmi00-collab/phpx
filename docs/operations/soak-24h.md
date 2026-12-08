# Runbook tren 24 jam PHPX (soak-long 1440 menit)

> Tujuan: melengkapi tren 60 mnt → 6 jam → **24 jam** (sisa `release-gates.md`).
> BUKAN SLA — slope + band RSS gateway + konservasi, di hardware terkunci
> `rc-hardware.md`. Rekomendasi platform: **Windows native persistent release**
> (PS 7, paralel) — segaris metodologi arsip 60 mnt + 6 jam.

## 1. Estimasi (ekstrapolasi arsip 6 jam: 73.600 req, 147 recycle)

- Total ≈ 294.000 req (`/` x200 per ronde, conc 8), durasi 24 jam
- Recycle ekspektasi ≈ total/500 ≈ 588 (`max_requests=500`), semua `recycle-budget`
- CSV: 1441 baris (1/mnt), log gateway kecil (`RUST_LOG=warn`), disk < 50 MB
- SLO sama dengan `resilience.md`: konservasi (`completed>0`,
  `failed/timeouts/rejected/circuit == 0`), `restarts == recycled`,
  `active/waiting == 0`, slope ≤ +10 KB/mnt, band ≤ 2048 KB

## 2. Preflight (wajib, 5 menit)

```powershell
powercfg /change standby-timeout-ac 0
powercfg /change hibernate-timeout-ac 0
powercfg /hibernate off
```

- [ ] Colok listrik, sleep/hibernate OFF (cek perintah di atas), layar boleh mati
- [ ] Tutup aplikasi berat; catat beban sisa (1 baris, arsipkan)
- [ ] Port 18081 bebas: `curl.exe -fsS http://127.0.0.1:18081/healthz` harus GAGAL (teu aya server)
- [ ] Disk ≥ 1 GB bebas; catat waktu mulai UTC yang direncanakan
- [ ] WSL/`wsl --shutdown`, restart Windows, update otomatis: JANGAN selama run

## 3. Perintah

```powershell
.\scripts\soak-long-windows.ps1 -Minutes 1440 -Concurrency 8 -Port 18081 -Mode persistent -Profile release -OutDir data/bench/soak-24h-persistent-release-win
```

Butuh ~2 menit build + 24 jam run. Jendela PowerShell **wajib tetap terbuka**
(atau jalankan via `pwsh -NoExit` + catat PID). Alternatif WSL:

```bash
bash scripts/soak-long.sh --minutes 1440 --concurrency 8 --mode persistent --profile release --out-dir data/bench/soak-24h-persistent-release-wsl
```

## 4. Monitoring (tanpa mengganggu run)

```powershell
Get-Content data/bench/soak-24h-persistent-release-win/phpx-soaklong-rss.csv | Select-Object -Last 3
(Get-Content data/bench/soak-24h-persistent-release-win/phpx-soaklong-rss.csv | Measure-Object -Line).Lines  # harapkan +1/mnt
```

Abort darurat: `Ctrl-C` (skrip menghentikan gateway) — arsip parsial tetap
disimpan dengan label `parsial-<menit>` + alasan, JANGAN dihapus.

## 5. Penutup + validasi

```powershell
.\scripts\check-soak-slo.ps1 data/bench/soak-24h-persistent-release-win
```

Lalu tulis `SUMMARY.md` di dir arsip (format meniru
`data/bench/soak-6h-persistent-release-win/SUMMARY.md`): total/konservasi,
recycle vs ekspektasi, RSS awal/akhir/min/maks/slope, durasi aktual.
Terakhir: update baris tren di `release-gates.md` + `resilience.md` +
tabel di bawah.

## 6. Riwayat tren (diisi bertahap)

| Durasi | Arsip | Hasil |
|---|---|---|
| 60 mnt | `soak-long-persistent-release/` | 12.600/12.600, slope +3,6 KB/mnt ✅ |
| 6 jam | `soak-6h-persistent-release-win/` | 73.600/73.600, slope -0,86 KB/mnt ✅ |
| 24 jam | (runbook ini) | ⏳ belum jalan |
