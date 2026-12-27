# MJR Browser Chromium (iOS)

Varian MJR Browser dengan mesin Chromium (Blink + V8), berdampingan dengan
varian WKWebView di repo yang sama. Overlay source Chromium di folder ini
berasal dari proyek Blinker Fluid (GPL-3.0, lihat LICENSE) dengan identitas
pengguna diganti penuh ke MJR Browser: nama, ikon, bundle ID
`com.bangmujer.mjrchrome` (varian JIT: akhiran `.jit`).

Build membutuhkan Mac + Xcode 16.2, depot_tools, ldid, dan sekitar 120 GB
disk; checkout Chromium pada revisi di BASE_COMMIT.txt, salin overlay `src/`
ini ke atasnya, lalu ikuti langkah gn/autoninja content_shell dan packaging
ldid seperti proyek asalnya. CI GitHub tidak dipakai untuk build Chromium
karena disk runner tidak mencukupi.

Hasil tes perangkat 2026-12-27 (iPhone 15, iOS 27.0): Speedometer 3.1
JITless 16,0 vs MJR WKWebView 28,96; venice.ai mulus. JIT membutuhkan
signing Apple ID sendiri (get-task-allow) + StikDebug.

## Credit

Varian Chromium ini berdiri di atas kerja **Blinker Fluid** oleh
**Nodesclock** (https://github.com/Nodesclock/Blinker-Fluid), port
Chromium Blink + V8 ke iOS berlisensi GPL-3.0. Terima kasih sudah
membuktikan Chromium bisa jalan di iOS modern dan membuka source-nya.
Ikon dan logo Blinker Fluid adalah karya Waguriii_draws dan tidak
dipakai di varian MJR ini. Kredit juga untuk proyek Reynard Browser
oleh Minh Ton yang menginspirasi Blinker Fluid, serta tim Chromium.

Aset biner (ikon, SF Symbols, Assets.car) disimpan sebagai
`chromium-assets.zip` di folder ini karena jalur push teks tidak membawa
biner; ekstrak zip itu ke dalam `chromium/` sebelum build.
