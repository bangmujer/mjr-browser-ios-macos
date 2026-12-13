// InspectionThemeScript.swift
//
// Sumber JS di bawah ini PERSIS Tema-Inspeksi-Liquid-Glass-v2.7.3.js
// (yang sudah lolos `node --check`), dibungkus raw string Swift #"""..."""#
// supaya backslash regex JS tidak perlu di-escape ulang. Jangan edit JS
// di sini langsung - edit berkas .js-nya, cek node, lalu regenerate
// literal ini.
// Header ==UserScript== dipertahankan untuk referensi; @match/@run-at
// yang berlaku adalah field `matches`/`atDocumentStart` di entri
// builtin (Browser.swift), bukan header ini. Tema TIDAK PERNAH memanggil
// setLanguage dan TIDAK PERNAH menulis fsp_lang: bahasa diatur toggle
// bawaan aplikasi web inspeksi (keputusan user 2026-12-13); tema hanya
// menerjemahkan string keras saat aplikasi sendiri berbahasa Inggris.

import Foundation

extension BrowserExtension {

    /// Tema Liquid Glass terang untuk web inspeksi (Opsi A, v2.7.3):
    /// kartu kaca, tombol Normal/Abnormal lebih besar, progres lebih
    /// jelas, header ringkas, daftar ruangan jadi kartu bertumpuk, bar
    /// progres minimalis, dan header fixed di luar form view. Hanya
    /// berjalan di host 10.128.4.218 dan 100.76.131.107 (lihat
    /// `matches` di entri builtin) dan aktif secara default.
    static func inspectionThemeSource() -> String {
        return #"""
        // ==UserScript==
        // @name         Tema Inspeksi — Liquid Glass
        // @namespace    mdm-local
        // @version      2.7.3
        // @description  Tema Liquid Glass terang untuk web inspeksi (Opsi A): kartu kaca, tombol Normal/Abnormal lebih besar, progres lebih jelas, header lebih ringkas, daftar ruangan ditata ulang jadi kartu bertumpuk, string Cina yang ditulis langsung oleh aplikasi dan data issue dwibahasa di Issue Ledger diterjemahkan saat bahasa Inggris aktif (bahasa diatur toggle bawaan aplikasi, tema tidak memaksa), bar progres minimalis di atas yang bisa diketuk untuk lompat ke item berikutnya yang belum diisi, dan header dibuat fixed di luar form view karena sticky WebKit lepas di batas scroll. Sejak v2.6, label segmen Open/Closed/Voided dan pesan kosongnya sengaja dibiarkan tidak diterjemahkan (diduga menghalangi konten ke-load). Hanya lokal di HP ini, tidak mengubah server atau data, bisa dimatikan dari sakelar userscript.
        // v2.7: judul ruangan panjang + chip instance-label + pil status tidak lagi meluber keluar kartu (lihat blok CSS v2.7).
        // v2.7.2: PEMAKSAAN BAHASA DIHAPUS TOTAL atas permintaan user (2026-12-13) — tema tidak pernah memanggil setLanguage dan tidak menulis preferensi bahasa; bahasa diatur toggle bawaan aplikasi. Tema hanya menerjemahkan string keras yang tidak masuk kamus, dan hanya saat aplikasi sendiri berbahasa Inggris (lang=en-US). CSS v2.7 tidak berubah.
        // v2.7.3: tab bar dipadatkan — tinggi 99px (66 + inset safe-area) jadi 66px, padding bawah 33px jadi 5px (probe perangkat 2026-12-13: bar 369x99, padB 33px, tombol 52px menempel di atas; pil sudah menempati zona safe-area). Margin/radius/kaca tidak berubah.
        // @match        *://10.128.4.218/*
        // @match        *://100.76.131.107/*
        // @grant        none
        // @run-at       document-idle
        // ==/UserScript==

        (function () {
          'use strict';

          var HOSTS = ['10.128.4.218', '100.76.131.107'];
          if (HOSTS.indexOf(location.hostname) < 0) return;
          if (window.__mjrLiquidGlassV273) return;
          window.__mjrLiquidGlassV273 = true;
          /* Gantikan tema v1.2 kalau masih terpasang: hanya satu tema yang boleh aktif. */
          var oldStyle = document.getElementById('mdm-ios26-inspection-theme');
          if (oldStyle && oldStyle.parentNode) oldStyle.parentNode.removeChild(oldStyle);
          /* v2.7: kalau v2.6 masih terpasang (style node ber-id sama), buang
             juga supaya hanya aturan v2.7 yang berlaku di halaman ini. */
          var prevStyle = document.getElementById('mdm-liquid-glass-inspection-theme');
          if (prevStyle && prevStyle.parentNode) prevStyle.parentNode.removeChild(prevStyle);

          /* Bahasa — KEBIJAKAN v2.7.2 (permintaan user 2026-12-13):
           Tema TIDAK PERNAH memanggil setLanguage dan TIDAK PERNAH menulis
           preferensi bahasa (fsp_lang). Bahasa diatur sepenuhnya oleh toggle
           bawaan aplikasi di pojok kanan atas, dan pilihannya tersimpan di
           aplikasi sendiri.
           Latar: v2.7.1 membuktikan pemanggilan setLanguage force saat boot
           membuat aplikasi mentok di app-shell (#main kosong). v2.7.1 sudah
           menundanya sampai render pertama, tapi user memilih pemaksaan
           dihapus total. Yang TETAP dikerjakan tema: menerjemahkan string
           keras yang ditulis langsung oleh aplikasi dan tidak masuk kamus
           toggle-nya (pil status jaringan, judul sync, string beku, baris
           issue) — dan HANYA saat aplikasi sendiri berbahasa Inggris
           (document.documentElement.lang === 'en-US', dijaga englishPill() /
           englishHardcoded()). Dalam mode Cina, observer tidak mengubah
           apa pun. Observer baru dipasang setelah render pertama aplikasi,
           supaya tidak menyentuh boot. */
          function firstRenderSeen() {
            try {
              var main = document.getElementById('main');
              if (main && main.innerHTML.length > 0) return true;
              var app = document.getElementById('app');
              if (app && app.className && String(app.className).indexOf('app-shell') < 0) return true;
              if (document.querySelector('.room-row, .inspection-card, .room-card, #formItems > *')) return true;
            } catch (e) { /* abaikan */ }
            return false;
          }
          (function waitFirstRender(attempt) {
            if (firstRenderSeen() || attempt >= 50) {
              try { console.log('[MJRT] render-pertama terdeteksi, observer terjemahan diaktifkan'); } catch (e) {}
              installTranslateObserver();
              return;
            }
            setTimeout(function () { waitFirstRender(attempt + 1); }, 200);
          })(0);
          /* Overlay pil status jaringan: string-nya ditulis langsung oleh
             aplikasi (bukan lewat kamus i18n) sehingga tidak pernah
             diterjemahkan. Hanya ganti teks yang persis sama, saat bahasa
             Inggris aktif; penugasan ulang oleh aplikasi ditangkap lagi. */
          var PILL_TEXT = {
            '在线 · 服务器识别': 'Online · Server recognition',
            '离线 · 手机本地识别': 'Offline · On-device recognition',
            '离线 · 本地模型准备中': 'Offline · On-device model preparing',
            '离线 · 联网后识别': 'Offline · Recognized after reconnecting'
          };
          var PILL_TITLE = '点击查看手机本地识别模型状态';
          var PILL_TITLE_EN = 'Tap to view on-device recognition model status';
          function englishPill() {
            if (document.documentElement.lang !== 'en-US') return;
            var pill = document.getElementById('recognitionNetworkStatus');
            if (pill) {
              var t = pill.textContent;
              if (Object.prototype.hasOwnProperty.call(PILL_TEXT, t)) pill.textContent = PILL_TEXT[t];
              if (pill.getAttribute('title') === PILL_TITLE) pill.setAttribute('title', PILL_TITLE_EN);
            }
            var sync = document.getElementById('syncBtn');
            if (sync) {
              var st = sync.getAttribute('title');
              if (st === '正在同步') sync.setAttribute('title', 'Syncing');
              else if (st === '网络正常') sync.setAttribute('title', 'Network OK');
              else if (st === '当前离线') sync.setAttribute('title', 'Currently offline');
            }
          }
          englishPill();
          /* String Cina yang ditulis LANGSUNG oleh aplikasi (bukan lewat kamus
             i18n) sehingga force setLanguage tidak pernah menyentuhnya:
             teks progres, tombol submit, eyebrow header, placeholder, dan
             label status. Hanya pola persis yang diganti, saat bahasa Inggris
             aktif; render ulang aplikasi ditangkap lagi oleh observer yang
             sama. Node ber-anak elemen dilewati supaya tidak menghapus ikon. */
          /* Data issue dwibahasa: judul/ruangan/deskripsi dari server berisi
             awalan Cina + Indonesia ("渗漏油检查 apakah ada..."). Hanya
             tampilannya yang dibersihkan dengan membuang gugus Cina dari
             node teks; node elemen (mis. <br>) dipertahankan, dan <br>
             yang tertinggal di ujung setelah deskripsi dikosongkan dibuang
             supaya tidak ada baris kosong. Idempotent: teks yang sudah
             bersih tidak berubah. */
          var CJK_RUN = /[\u4e00-\u9fff\u3400-\u4dbf\uf900-\ufaff]+/g;
          function stripCJKText(s) {
            return (s || '').replace(CJK_RUN, ' ').replace(/\s+/g, ' ').trim();
          }
          function stripCJKDeep(el) {
            var nodes = el.childNodes || [];
            for (var i = 0; i < nodes.length; i++) {
              var n = nodes[i];
              if (n.nodeType === 3) n.textContent = stripCJKText(n.textContent);
              else if (n.nodeType === 1) stripCJKDeep(n);
            }
            var pruned = true;
            while (pruned) {
              pruned = false;
              var kids = el.childNodes || [];
              var lastText = -1, lastBr = -1;
              for (var j = 0; j < kids.length; j++) {
                if (kids[j].nodeType === 3 && stripCJKText(kids[j].textContent) !== '') lastText = j;
                if (kids[j].nodeType === 1 && kids[j].tagName === 'BR') lastBr = j;
              }
              if (lastBr > lastText && lastText >= 0) { el.removeChild(kids[lastBr]); pruned = true; }
            }
          }
          function stripIssueRows() {
            var sels = ['.issue-row strong', '.issue-row small', '.form-head h2', '.detail-item h3'];
            for (var a = 0; a < sels.length; a++) {
              var list = document.querySelectorAll(sels[a]);
              for (var b = 0; b < list.length; b++) stripCJKDeep(list[b]);
            }
          }
          function englishHardcoded() {
            if (document.documentElement.lang !== 'en-US') return;
            var el, t, nt, i, j, k;
            el = document.getElementById('formProgressText');
            if (el && (t = el.textContent) && t.indexOf('已填') >= 0) {
              el.textContent = t.replace(/已填 (\d+)\/(\d+) · 冻结 (\d+) 项/, 'Filled $1/$2 · Frozen $3');
            }
            el = document.querySelector('.inspection-submit button');
            if (el && (t = el.textContent)) {
              nt = t.replace('确认提交巡检（全部已冻结）', 'Confirm submission (all frozen)')
                .replace(/完成现场巡检，待确认（(\d+)\/(\d+)）/, 'Complete inspection, pending confirmation ($1/$2)')
                .replace(/完成现场巡检（(\d+)\/(\d+)）/, 'Complete inspection ($1/$2)');
              if (nt !== t) el.textContent = nt;
            }
            el = document.querySelector('.header-copy small');
            if (el && (t = el.textContent) && (t.indexOf('生产日') >= 0 || t.indexOf('次日') >= 0)) {
              el.textContent = t.replace(/生产日/g, 'Production date').replace(/次日/g, 'next day ');
            }
            var inputs = document.querySelectorAll('input[placeholder="备注（可选）"],textarea[placeholder="备注（可选）"],input[placeholder="备注（必填）"],textarea[placeholder="备注（必填）"],textarea[placeholder="说明已经采取的处理措施和处理结果"]');
            for (i = 0; i < inputs.length; i++) {
              var ph = inputs[i].getAttribute('placeholder');
              if (ph === '备注（可选）') inputs[i].setAttribute('placeholder', 'Remark (optional)');
              else if (ph === '备注（必填）') inputs[i].setAttribute('placeholder', 'Remark (required)');
              else if (ph) inputs[i].setAttribute('placeholder', 'Describe the actions taken and the result');
            }
            var mains = document.querySelectorAll('.row-main small');
            for (i = 0; i < mains.length; i++) {
              var mt = mains[i].textContent;
              if (mt && (mt.indexOf('生产日') >= 0 || mt.indexOf('次日') >= 0)) mains[i].textContent = mt.replace(/生产日/g, 'Production date').replace(/次日/g, 'next day ');
            }
            el = document.getElementById('roomListCount');
            if (el && (t = el.textContent)) {
              nt = t.replace(/^(\d+) 个$/, '$1 rooms');
              if (nt !== t) el.textContent = nt;
            }
            var titles = document.querySelectorAll('.section-title h2');
            for (k = 0; k < titles.length; k++) {
              var hd = titles[k];
              if (hd.childElementCount > 0) continue;
              var ht = hd.textContent;
              if (ht === '配电室列表') hd.textContent = 'Electrical Room List';
              else if (ht === '异常信息') hd.textContent = 'Issue Details';
              else if (ht === '现场闭环') hd.textContent = 'On-site Closure';
              else if (ht === '处理记录') hd.textContent = 'Handling Records';
              else if (/^[A-Za-z0-9_-]+\s+异常$/.test(ht)) hd.textContent = ht.replace(/\s+异常$/, ' Issues');
            }
            var nodes = document.querySelectorAll('.item-state.frozen,.status-pill.gray,.row-meta small,.item-aux-row button,.photo-action');
            for (j = 0; j < nodes.length; j++) {
              var n = nodes[j];
              if (n.childElementCount > 0) continue;
              var s = n.textContent;
              if (!s) continue;
              var r = s.replace(/^已冻结$/, 'Frozen')
                .replace(/本次冻结 (\d+) 项/, 'Frozen $1 items')
                .replace(/冻结 (\d+) 项/, 'Frozen $1 items')
                .replace(/^查看隐患 (#\d+)$/, 'View issue $1')
                .replace(/^已拍 (\d+) 张$/, '$1 photos taken')
                .replace(/^拍摄照片 · 必拍$/, 'Take photo · Required')
                .replace(/^拍照$/, 'Photo');
              if (r !== s) n.textContent = r;
            }
            /* v2.6: terjemahan segmen Open/Closed/Voided + pesan kosong
               tabnya DIHAPUS atas permintaan user (2026-12-08) — diduga
               penyebab konten tidak mau loading saat tema aktif (tema mati
               = langsung muat). Label segmen dan pesan kosong dibiarkan
               apa adanya. Jangan tambahkan lagi tanpa tes muat ulang
               di perangkat. */
            stripIssueRows();
          }
          /* v2.7.1: observer terjemahan + englishHardcoded() pertama HANYA
             setelah render pertama aplikasi — dipanggil activateTranslation(). */
          function installTranslateObserver() {
            englishHardcoded();
            if ('MutationObserver' in window) {
              new MutationObserver(function () { englishPill(); englishHardcoded(); }).observe(document.documentElement, { subtree: true, childList: true, characterData: true, attributes: true, attributeFilter: ['title'] });
            }
          }

          var css = [
            '/* Tema Liquid Glass v2 — Web Inspeksi. Fondasi dari tema iOS 26 v1.2 (mobile.css v6.6.6): hanya menimpa tampilan, tidak mengubah z-index atau perilaku. Posisi header diatur pinHeader() di JS (fixed di luar form view, karena sticky WebKit lepas di batas scroll); CSS di sini tidak mengubah position. Aksen mengikuti identitas #237BFA/#23C8D8. */',
            '.ios-header{',
            '  background:rgba(255,255,255,.78);',
            '  -webkit-backdrop-filter:saturate(180%) blur(28px);',
            '  backdrop-filter:saturate(180%) blur(28px);',
            '  border-bottom:.5px solid rgba(60,60,67,.12);',
            '  box-shadow:inset 0 1px 0 rgba(255,255,255,.65);',
            '}',
            '.header-copy small{text-transform:uppercase;letter-spacing:.07em;font-size:11px;font-weight:700}',
            '.header-copy h1{letter-spacing:-.03em}',
            '.nav-button{border-radius:50%;transition:background-color .15s}',
            '.nav-button:active{background:rgba(120,120,128,.14)}',
            '.mobile-i18n-toggle{border-radius:10px}',
            '',
            '/* Tab bar: pil kaca mengambang. bottom sengaja TIDAK disentuh — posisi diatur script pengangkat MDM. v2.7.3: tinggi dipadatkan (lihat catatan versi) — margin/radius/kaca tidak berubah. */',
            '.ios-tabbar{',
            '  margin:0 12px;',
            '  height:66px !important;',
            '  padding-bottom:5px !important;',
            '  border:.5px solid rgba(60,60,67,.12) !important;',
            '  border-radius:30px !important;',
            '  background:rgba(255,255,255,.80) !important;',
            '  -webkit-backdrop-filter:saturate(180%) blur(28px) !important;',
            '  backdrop-filter:saturate(180%) blur(28px) !important;',
            '  box-shadow:0 12px 32px rgba(0,0,0,.14),inset 0 1px 0 rgba(255,255,255,.70) !important;',
            '  overflow:hidden;',
            '}',
            '.ios-tabbar button{margin:4px 6px;border-radius:20px;transition:background-color .18s,color .18s,transform .12s}',
            '.ios-tabbar button:active{transform:scale(.94)}',
            '.ios-tabbar button.active{background:rgba(35,123,250,.12)}',
            '.ios-tabbar em{box-shadow:0 0 0 2px rgba(255,255,255,.92)}',
            '',
            '/* Kartu: radius lebih besar, border halus, bayangan berlapis. */',
            '.card,.inspection-card,.form-head,.inspection-home-map-card{',
            '  border-radius:20px;',
            '  border:1px solid rgba(60,60,67,.08);',
            '  box-shadow:0 1px 2px rgba(0,0,0,.04),0 12px 28px rgba(0,0,0,.06);',
            '}',
            '.frozen-item{border:1px solid #d8e0e8;border-radius:0;background:#f4f7fa}',
            '.summary-card{',
            '  border-radius:22px;',
            '  background:linear-gradient(150deg,#2f8bff,#1f6ae0);',
            '  border:1px solid rgba(255,255,255,.25);',
            '  box-shadow:0 16px 36px rgba(35,123,250,.35),inset 0 1px 0 rgba(255,255,255,.35);',
            '}',
            '.summary-grid div{border-radius:14px;background:rgba(255,255,255,.18);border:1px solid rgba(255,255,255,.14)}',
            '',
            '/* Baris: umpan balik sentuhan halus. */',
            '.room-row,.record-row,.issue-row,.setting-row{transition:background-color .15s}',
            '.room-row:active,.record-row:active,.issue-row:active,.setting-row:active{background:#f2f2f7}',
            '',
            '/* Segmented control gaya iOS 26. */',
            '.segmented{border-radius:14px;padding:3px;background:rgba(118,118,128,.14);border:.5px solid rgba(60,60,67,.06)}',
            '.segmented button{border-radius:11px;height:32px;font-weight:500}',
            '.segmented button.active{background:#fff;box-shadow:0 3px 10px rgba(0,0,0,.14),inset 0 1px 0 rgba(255,255,255,.8);font-weight:600}',
            '',
            '/* Tombol: gradien kaca + bayangan + skala saat ditekan. */',
            '.primary-button{',
            '  border-radius:16px;',
            '  background:linear-gradient(180deg,#3a8bff,#1f6ae0);',
            '  box-shadow:0 10px 24px rgba(35,123,250,.35),inset 0 1px 0 rgba(255,255,255,.35);',
            '  transition:transform .12s,filter .15s;',
            '}',
            '.primary-button:active{transform:scale(.98);filter:brightness(1.05)}',
            '.primary-button:disabled{background:#aeaeb2;box-shadow:none}',
            '.secondary-button{border-radius:16px;background:rgba(255,255,255,.85);border:.5px solid rgba(60,60,67,.18);box-shadow:0 1px 2px rgba(0,0,0,.04)}',
            '.destructive-button{border-radius:16px;background:linear-gradient(180deg,#ff5147,#f5322a);box-shadow:0 10px 24px rgba(255,59,48,.30),inset 0 1px 0 rgba(255,255,255,.3)}',
            '.action-button{border-radius:14px;background:rgba(255,255,255,.9);box-shadow:0 1px 2px rgba(0,0,0,.04);transition:transform .12s}',
            '.action-button:active{transform:scale(.98)}',
            '.action-button.secondary{border-color:rgba(60,60,67,.18)}',
            '.option-button{border-radius:14px;transition:transform .12s,box-shadow .15s,border-color .15s}',
            '.option-button:active{transform:scale(.98)}',
            '.option-button.selected.normal{box-shadow:0 0 0 3px rgba(52,199,89,.15)}',
            '.option-button.selected.abnormal{box-shadow:0 0 0 3px rgba(255,59,48,.12)}',
            '',
            '/* Input: radius 14 + cincin fokus. */',
            '.text-field,.numeric-row input,.inspection-room-search input,.inspection-home-map-toolbar select,.remark-input{',
            '  border-radius:14px;',
            '  border:1px solid rgba(60,60,67,.22);',
            '}',
            '.text-field:focus,.numeric-row input:focus,.inspection-room-search input:focus,.inspection-home-map-toolbar select:focus{',
            '  border-color:rgba(35,123,250,.6);',
            '  box-shadow:0 0 0 4px rgba(35,123,250,.12);',
            '  outline:none;',
            '}',
            '',
            '/* Foto, progres, kotak pengenalan, notice. */',
            '.photo-thumb{border-radius:14px;box-shadow:0 4px 14px rgba(0,0,0,.10)}',
            '.photo-action{border-radius:12px}',
            '.progress{height:6px;border-radius:999px;background:rgba(120,120,128,.16)}',
            '.progress i{border-radius:999px;background:linear-gradient(90deg,#237bfa,#23c8d8)}',
            '.recognition-box{border-radius:16px;border:1px solid rgba(35,123,250,.14)}',
            '.notice{border-radius:14px;border:1px solid rgba(60,60,67,.08)}',
            '.notice.orange{border-color:rgba(255,149,0,.25)}',
            '.notice.green{border-color:rgba(52,199,89,.25)}',
            '.notice.red{border-color:rgba(255,59,48,.25)}',
            '',
            '/* Bottom sheet: radius 28, backdrop blur, grabber lebih tegas. Posisi/bottom tidak disentuh. */',
            '.ios-sheet{',
            '  border-radius:28px 28px 0 0;',
            '  box-shadow:0 -24px 60px rgba(0,0,0,.22);',
            '}',
            '.sheet-grabber{width:48px;height:6px;background:#aeaeb2}',
            '.sheet-backdrop{background:rgba(0,0,0,.36);-webkit-backdrop-filter:blur(6px);backdrop-filter:blur(6px)}',
            '.sheet-detail{border-radius:16px;border:1px solid rgba(60,60,67,.08);box-shadow:0 1px 2px rgba(0,0,0,.04)}',
            '.sheet-actions{gap:12px}',
            '.sheet-title h2{letter-spacing:-.02em}',
            '',
            '/* Login: kartu kaca. */',
            '.login-overlay{background:linear-gradient(160deg,#dbeafe,#f2f2f7 55%,#ffffff)}',
            '.system-login > .system-login-card{',
            '  border-radius:28px;',
            '  background:rgba(255,255,255,.86);',
            '  -webkit-backdrop-filter:blur(30px) saturate(180%);',
            '  backdrop-filter:blur(30px) saturate(180%);',
            '  border:1px solid rgba(255,255,255,.75);',
            '  box-shadow:0 30px 80px rgba(0,45,120,.22),inset 0 1px 0 rgba(255,255,255,.85);',
            '}',
            '.system-login > .system-login-card > .system-login-title{letter-spacing:-.02em}',
            '.system-login > .system-login-card > input{border-radius:14px}',
            '.system-login > .system-login-card > .system-login-submit{',
            '  border-radius:16px;',
            '  background:linear-gradient(180deg,#3a8bff,#1f6ae0);',
            '  box-shadow:0 10px 24px rgba(35,123,250,.35),inset 0 1px 0 rgba(255,255,255,.35);',
            '}',
            '.system-login > .system-login-card > .system-login-submit:disabled{background:#aeaeb2;box-shadow:none}',
            '.system-login > .system-login-card > .i18n-login-toggle{border-radius:10px;background:rgba(255,255,255,.85)}',
            '',
            '/* Toast + legenda peta: material kaca gelap/terang. */',
            '.toast{',
            '  border-radius:16px;',
            '  background:rgba(28,28,30,.84);',
            '  -webkit-backdrop-filter:blur(24px) saturate(150%);',
            '  backdrop-filter:blur(24px) saturate(150%);',
            '  border:.5px solid rgba(255,255,255,.16);',
            '  box-shadow:0 12px 32px rgba(0,0,0,.25);',
            '}',
            '.inspection-home-map-legend{',
            '  background:rgba(255,255,255,.82);',
            '  -webkit-backdrop-filter:blur(16px) saturate(160%);',
            '  backdrop-filter:blur(16px) saturate(160%);',
            '  border-radius:12px;',
            '  box-shadow:0 8px 20px rgba(35,52,79,.10);',
            '}',
            '.profile-name h2{letter-spacing:-.02em}',
            '',
            '/* v2 — Liquid Glass (Opsi A): ruang form lebih lega, tombol lebih besar, status lebih tegas. */',
            '/* Header bawaan 31px membuat judul ruangan 4 baris: susutkan ke 21px + eyebrow dibatasi 2 baris. */',
            '.header-copy h1{font-size:21px;line-height:1.2;letter-spacing:-.02em}',
            '.header-copy small{display:-webkit-box;-webkit-line-clamp:2;-webkit-box-orient:vertical;overflow:hidden;font-size:11px;line-height:1.35}',
            '',
            '/* v2.2 — daftar ruangan (bagian depan): baris yang menyempit karena pil status nowrap ditata ulang jadi kartu bertumpuk: nama lebar penuh, meta di bawah, status membungkus. Chevron tetap di kanan, vertikal tengah. */',
            '.room-row{display:grid;grid-template-columns:minmax(0,1fr) auto;column-gap:10px;align-items:center;width:100%;text-align:left;padding:14px 16px}',
            '.room-row .row-main{grid-column:1;grid-row:1;display:flex;flex-direction:column;gap:3px;min-width:0}',
            '.room-row .row-main strong{font-size:17px;line-height:1.32;overflow-wrap:break-word}',
            '.room-row .row-main small{font-size:13px;line-height:1.45;color:var(--secondary);white-space:normal;overflow-wrap:break-word}',
            '.room-row .row-meta{grid-column:1;grid-row:2;display:flex;flex-wrap:wrap;align-items:center;gap:6px 8px;margin-top:8px;text-align:left}',
            '.room-row .row-meta .status-pill{max-width:none;white-space:nowrap}',
            '.room-row .row-meta small{font-size:12px;line-height:1.4;color:var(--secondary)}',
            '.room-row .chevron{grid-column:2;grid-row:1 / span 2;align-self:center}',
            '/* Di tampilan form, tabbar disembunyikan aplikasi, jadi bantalan bawah 78px bawaan hanya ruang mati: susutkan. Tampilan lain tidak disentuh. */',
            '#app.inspection-form-view{padding-bottom:calc(28px + env(safe-area-inset-bottom)) !important}',
            '.inspection-card{padding:18px}',
            '.item-title b{flex-basis:30px;height:30px;border-radius:10px;font-size:14px}',
            '.item-state{padding:6px 10px;font-size:12px;font-weight:800}',
            '.option-grid{gap:10px}',
            '.option-button{height:48px;font-size:16px;font-weight:700}',
            '.option-button.selected.normal{background:rgba(52,199,89,.12);box-shadow:0 0 0 3px rgba(52,199,89,.18)}',
            '.option-button.selected.abnormal{background:rgba(255,59,48,.10);box-shadow:0 0 0 3px rgba(255,59,48,.14)}',
            '.numeric-row{gap:10px}',
            '.numeric-row label{font-size:15px;font-weight:600}',
            '.numeric-row input{min-height:46px;font-size:17px}',
            '.item-aux-row .text-field{min-height:46px}',
            '.photo-action{height:46px;font-size:13px;border-radius:13px}',
            '.form-head .progress{height:8px}',
            '.form-head .progress i{background:linear-gradient(90deg,#237bfa,#23c8d8)}',
            '.inspection-submit .primary-button{min-height:54px}',
            '',
            '/* v2.3 — widget lokal: satu bar progres minimalis di atas. Diketuk untuk lompat ke item berikutnya yang belum diisi. Node milik tema sendiri (id mjr-*), tidak menyentuh node halaman. */',
            '#mjr-slim-progress{position:fixed;top:0;left:0;right:0;z-index:40;display:block;width:100%;margin:0;border:0;border-bottom:.5px solid rgba(60,60,67,.12);border-radius:0;padding:calc(8px + env(safe-area-inset-top)) 16px 10px;background:rgba(255,255,255,.82);-webkit-backdrop-filter:saturate(180%) blur(24px);backdrop-filter:saturate(180%) blur(24px);font:inherit;color:#0b1220;text-align:left;cursor:pointer;-webkit-appearance:none;appearance:none}',
            '#mjr-slim-progress:active{background:rgba(242,242,247,.94)}',
            '#mjr-slim-progress .mjr-slim-top{display:flex;align-items:baseline;gap:8px}',
            '#mjr-slim-progress .mjr-slim-title{flex:1;min-width:0;font-size:14px;font-weight:700;color:#0b1220;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}',
            '#mjr-slim-progress .mjr-slim-go{flex-shrink:0;font-size:14px;font-weight:700;color:#237bfa}',
            '#mjr-slim-progress .mjr-slim-meta{display:block;font-size:11px;font-weight:600;color:#8e8e93;margin-top:1px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}',
            '#mjr-slim-progress .mjr-slim-fill{display:block;height:4px;margin-top:7px;border-radius:999px;background:linear-gradient(90deg,#237bfa,#23c8d8)}',
            '',
            '',
            '/* v2.7 — teks panjang (laporan 2026-12-13, foto ruangan 14/15): judul ruangan yang sangat panjang tetap tampil lengkap (tanpa potong) tapi lebih kecil + rata seimbang; chip instance-label bawaan nowrap + inline-flex mendesak pil status keluar kartu, jadikan inline yang membungkus di dalam kartu; baris judul boleh menyusut supaya pil tidak terpotong. */',
            '.header-copy h1{font-size:19px;line-height:1.28;font-weight:600;overflow-wrap:break-word;text-wrap:balance}',
            '.item-title{min-width:0}',
            '.item-title h3{min-width:0;overflow-wrap:break-word}',
            '.item-title .item-state{flex-shrink:0}',
            '.item-title h3 .instance-label{display:inline;white-space:normal;overflow-wrap:break-word;-webkit-box-decoration-break:clone;box-decoration-break:clone;line-height:1.6}',
            '',
            '@media (prefers-reduced-motion: reduce){',
            '  .ios-tabbar button,.primary-button,.action-button,.option-button,.room-row,.record-row,.issue-row,.setting-row{transition:none}',
            '}'
          ].join('\n');

          var style = document.createElement('style');
          style.id = 'mdm-liquid-glass-inspection-theme';
          style.setAttribute('data-mdm-theme', 'liquid-glass-inspection');
          style.textContent = css;
          (document.head || document.documentElement).appendChild(style);

          /* Widget lokal v2.3: bar progres minimalis di atas, diketuk untuk
             lompat ke item berikutnya yang belum diisi.
             Murni tampilan/navigasi: tidak membaca cookie/storage, tidak
             mengubah data, tidak menyentuh handler halaman. Semua dibungkus
             try/catch; kalau gagal, tema CSS di atas tetap jalan. */
          try {
            var host = document.body || document.documentElement;

            var bar = document.createElement('button');
            bar.id = 'mjr-slim-progress';
            bar.type = 'button';
            bar.setAttribute('aria-label', 'Go to next unfilled item');
            bar.style.display = 'none';
            bar.innerHTML = '<span class="mjr-slim-top"><span class="mjr-slim-title"></span><span class="mjr-slim-go"></span></span><span class="mjr-slim-meta"></span><i class="mjr-slim-fill"></i>';
            host.appendChild(bar);

            function isFormView() {
              var app = document.getElementById('app');
              return !!(app && app.classList && app.classList.contains('inspection-form-view'));
            }
            /* v2.5: sematkan header di luar form view. Sticky bawaan halaman
               lepas di batas scroll (docTop membeku di scrollHeight -
               viewportHeight, terbukti di log [STICKY] v1.2.5 walau body
               padding sudah 158px) — position:fixed tidak punya batas itu,
               dan tombol Copy [STICKY] yang fixed terbukti tetap diam saat
               halaman digulir. Di form view header sengaja dibiarkan
               menggulir pergi (desain halaman), jadi semua gaya inline
               dibersihkan saat kembali ke form. padding-top #main dijaga
               sama dengan tinggi header + padding aslinya supaya isi tidak
               melompat ke bawah header. Hanya menulis gaya kalau keadaan
               berubah, supaya tidak memicu layout di tiap render. */
            var pinnedState = null;
            var mainPadOrig = null;
            function pinHeader() {
              try {
                var header = document.querySelector('.ios-header');
                var main = document.getElementById('main');
                if (!header || !main) return;
                if (isFormView()) {
                  if (pinnedState !== 'form') {
                    header.style.position = '';
                    header.style.top = '';
                    header.style.left = '';
                    header.style.right = '';
                    header.style.zIndex = '';
                    main.style.paddingTop = '';
                    pinnedState = 'form';
                  }
                  return;
                }
                var h = header.offsetHeight || 0;
                if (!h) return;
                if (pinnedState !== h) {
                  if (mainPadOrig === null) {
                    try { mainPadOrig = (window.getComputedStyle ? window.getComputedStyle(main).paddingTop : '') || '0px'; }
                    catch (e) { mainPadOrig = '0px'; }
                  }
                  header.style.position = 'fixed';
                  header.style.top = '0px';
                  header.style.left = '0px';
                  header.style.right = '0px';
                  header.style.zIndex = '20';
                  main.style.paddingTop = 'calc(' + mainPadOrig + ' + ' + h + 'px)';
                  pinnedState = h;
                }
              } catch (e) { /* abaikan: header tetap sticky bawaan */ }
            }
            function stripCJK(s) {
              var t = (s || '').replace(/^[\u4e00-\u9fff\u3400-\u4dbf]+/, '').trim();
              return t || (s || '').trim();
            }
            function currentTarget() {
              var cards = document.querySelectorAll('#formItems .inspection-card');
              for (var i = 0; i < cards.length; i++) {
                var st = cards[i].querySelector('.item-state');
                if (st && st.classList && st.classList.contains('incomplete')) {
                  var h = cards[i].querySelector('.item-title h3');
                  var num = cards[i].querySelector('.item-title b');
                  return { el: cards[i], n: num ? num.textContent.trim() : String(i + 1), title: stripCJK(h ? h.textContent : '') };
                }
              }
              return null;
            }
            function refreshWidgets() {
              try {
                if (!isFormView()) { bar.style.display = 'none'; return; }
                /* Isi selalu segar walau bar sedang tersembunyi; hanya
                   visibilitas yang bergantung pada scroll. */
                var t = currentTarget();
                if (t) {
                  var label = 'Next unfilled:  Item ' + t.n + '  ·  ' + t.title.slice(0, 34);
                  if (t.title.length > 34) label += '…';
                  bar.querySelector('.mjr-slim-title').textContent = label;
                  bar.querySelector('.mjr-slim-go').textContent = '↓';
                  bar.setAttribute('aria-label', 'Go to next unfilled item: Item ' + t.n);
                } else {
                  bar.querySelector('.mjr-slim-title').textContent = 'All items filled ✓';
                  bar.querySelector('.mjr-slim-go').textContent = '';
                  bar.setAttribute('aria-label', 'All items filled');
                }
                /* Cerminkan progres milik halaman sendiri. */
                var pct = document.getElementById('formProgress');
                var ptxt = document.getElementById('formProgressText');
                bar.querySelector('.mjr-slim-meta').textContent = ptxt ? ptxt.textContent.trim() : '';
                bar.querySelector('.mjr-slim-fill').style.width = (pct && pct.style.width) ? pct.style.width : '0%';
                /* Muncul hanya setelah progres bawaan halaman tergulir hilang,
                   supaya tidak menumpuk header di atas. */
                bar.style.display = (window.scrollY > 160) ? '' : 'none';
              } catch (e) { /* widget gagal diam-diam: tema tetap jalan */ }
            }
            bar.addEventListener('click', function () {
              try {
                var t = currentTarget();
                if (t && t.el.scrollIntoView) t.el.scrollIntoView({ behavior: 'smooth', block: 'start' });
              } catch (e) { /* abaikan */ }
            });
            if ('MutationObserver' in window) {
              var main = document.getElementById('main');
              if (main) {
                new MutationObserver(function () { refreshWidgets(); pinHeader(); }).observe(main, { subtree: true, childList: true, attributes: true, attributeFilter: ['class'] });
              }
            }
            window.addEventListener('scroll', refreshWidgets, { passive: true });
            window.addEventListener('resize', refreshWidgets);
            window.addEventListener('resize', pinHeader);
            refreshWidgets();
            pinHeader();
          } catch (e) { /* abaikan: tema CSS tetap aktif */ }
        })();

        """#
    }
}
