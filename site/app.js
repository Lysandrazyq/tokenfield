(function () {
  'use strict';

  const i18n = {
    zh: {
      htmlLang: 'zh-CN',
      pageTitle: 'Tokenfield 额度终端 · 开源 Mac 原生 AI 进度与双弧额度',
      langBtn: 'EN',
      navShowcase: '实机界面',
      navPlayground: '互动体验',
      navDownload: '下载',
      topDownload: '下载 v1.0.0',
      eyebrow: 'OPEN SOURCE · Tokenfield 1.0.0 · 纯本地只读',
      heroTitle: '抬眼看进度，顺手查额度。',
      heroCta: '下载 macOS 版 ↓',
      heroSpec: 'Apple 芯片（arm64） · macOS 14+ · 开源免费',
      dockLive: '实时进度',
      dockOverview: '概览与账本',
      dockZoom: '放大 ↗',
      playHeading: '直接上手试一试',
      tabQuota: '双弧额度',
      tabCapsule: '菜单栏胶囊',
      tabCards: 'GitHub 卡片',
      tabCurrency: '多币种',
      presetNormal: '正常',
      presetWaste: '快重置',
      presetExhausted: '已用完',
      win5h: '5 小时窗口',
      win7d: '7 天窗口',
      modeSplit: '并行',
      modeSingle: '单任务',
      modeIdle: '空闲',
      cardsTag: 'GITHUB PROFILE CARDS · 500×312 等高并排',
      themeLight: '浅色',
      themeDark: '深色',
      cardsStatus: '支持自选展示 Agent、自定义 7–180 天范围、4 套配色、柱状图/热力格切换、中/英卡片与隐藏金额改显连续活跃天数。',
      curRow1: 'ChatGPT Plus',
      curRow2: '日元订阅',
      curRow3: '人民币订阅',
      dlHeading: 'macOS 原生开源版',
      dlMeta: 'v1.0.0（Build 6） · Apple Silicon (arm64)',
      dlDmg: '下载 .dmg ↓',
      dlSource: 'GitHub 源码 ↗',
      dlAll: '全部版本 ↗',
      platMac: 'v1.0.0 现已提供',
      platLangK: '界面语言',
      platLangV: '简体中文 · English',
      platHostK: '托管方式',
      changelogTitle: '更新日志 · v1.0.0',
      changelogHTML: [
        '<li><strong>五源实时进度与双弧额度</strong>：菜单栏灵动胶囊实时追踪 Claude Code / Codex / Gemini CLI / Cursor / Antigravity 任务阶段，配套 5h/7d 双弧额度环与桌面小组件。</li>',
        '<li><strong>GitHub 主页卡片与高清分享图</strong>：纯本地生成 500×312 等高明暗 SVG 推至 GitHub 主页，支持自定义展示 Agent、7–180 天范围、4 套配色、柱状图/热力格、连续活跃 Streak、一键导出 @2x 高清 PNG 与 Git 只读连通测试。</li>',
        '<li><strong>原生苹果风双语界面</strong>：支持跟随系统语言或在设置页实时切换简体中文 / English，卡片、文档与官网全面双语化。</li>',
        '<li><strong>纯本地只读隐私承诺</strong>：所有日志解析与渲染均在本机完成，绝不上传任何对话正文、提示词或源码，不接触任何 Git 凭据。</li>'
      ].join(''),
      installTitle: '首次安装说明',
      installBody: '打开 DMG 将「额度终端.app」拖入「应用程序」；当前开源安装包采用临时签名（未经过 Apple 公证），首次打开如遇系统提示，可先核对 .sha256 校验和，再在「系统设置 → 隐私与安全性」点击「仍要打开」。',
      footerCopy: 'Tokenfield 额度终端 · v1.0.0 开源版',
      footerIssues: '反馈与建议 ↗',
      lbRaw: '原图 ↗',
      githubUrl: 'https://github.com/Lysandrazyq/tokenfield',
      screens: {
        live: { title: '实时进度', caption: '5 源 AI 工具同屏追踪 · 零对话正文存储' },
        overview: { title: '概览与账本', caption: '5h/7d 剩余额度与多币种订阅账单一屏汇总' }
      },
      quotaStates: {
        normal: { sl: '76%', ll: '88%', sr: '21:42 重置', lr: '周一 08:00 重置', msg: '两个周期都有余量，可以继续使用。' },
        waste: { sl: '38%', ll: '42%', sr: '45 分钟后重置', lr: '3 小时后重置', msg: '临近重置还有余量，每周期提醒一次。' },
        exhausted: { sl: '待周重置', ll: '0%', sr: '跟随 7 天恢复', lr: '周一 08:00 重置', msg: '周额度用尽，恢复可用时再通知。' }
      },
      capStates: {
        split: { cap: ['修改文件', '执行命令'], st: '2 项任务进行中', ti: '整理界面布局', mo: 'Antigravity · 编辑 SwiftUI 视图' },
        single: { cap: ['运行测试'], st: '1 项任务进行中', ti: '验证额度提醒', mo: 'Codex · 运行项目测试' },
        idle: { cap: ['额度终端'], st: '当前空闲', ti: '暂无运行中的任务', mo: '新任务出现时菜单栏实时更新' }
      },
      timerPrefix: '已运行 ',
      agentAction: (name) => `切回 ${name} 任务窗口 ↗`
    },
    en: {
      htmlLang: 'en',
      pageTitle: 'Tokenfield · Glanceable AI Progress & Dual-Arc Quotas for Mac',
      langBtn: '中文',
      navShowcase: 'Showcase',
      navPlayground: 'Interactive',
      navDownload: 'Download',
      topDownload: 'Download v1.0.0',
      eyebrow: 'OPEN SOURCE · Tokenfield 1.0.0 · Local-First',
      heroTitle: 'Glanceable progress. Effortless quota tracking.',
      heroCta: 'Download for Mac ↓',
      heroSpec: 'Apple Silicon (arm64) · macOS 14+ · Free & Open Source',
      dockLive: 'Live Activity',
      dockOverview: 'Overview & Ledger',
      dockZoom: 'Expand ↗',
      playHeading: 'Try it right here',
      tabQuota: 'Dual-Arc Quota',
      tabCapsule: 'Menu Bar Capsule',
      tabCards: 'GitHub Cards',
      tabCurrency: 'Currencies',
      presetNormal: 'Healthy',
      presetWaste: 'Resetting Soon',
      presetExhausted: 'Depleted',
      win5h: '5-Hour Window',
      win7d: '7-Day Window',
      modeSplit: 'Parallel',
      modeSingle: 'Single',
      modeIdle: 'Idle',
      cardsTag: 'GITHUB PROFILE CARDS · 500×312 SIDE BY SIDE',
      themeLight: 'Light',
      themeDark: 'Dark',
      cardsStatus: 'Pick visible agents, customize 7–180 day windows, choose from 4 palettes, toggle Bars or Heatmap, switch card language, or swap cost for Active Streak.',
      curRow1: 'ChatGPT Plus',
      curRow2: 'JPY Plan',
      curRow3: 'CNY Plan',
      dlHeading: 'Tokenfield for macOS',
      dlMeta: 'v1.0.0 (Build 6) · Apple Silicon (arm64)',
      dlDmg: 'Download .dmg ↓',
      dlSource: 'Source on GitHub ↗',
      dlAll: 'All Releases ↗',
      platMac: 'v1.0.0 Available',
      platLangK: 'Languages',
      platLangV: 'English · 简体中文',
      platHostK: 'Hosted On',
      changelogTitle: 'Release Notes · v1.0.0',
      changelogHTML: [
        '<li><strong>5-Agent Live Progress & Dual-Arc Quotas</strong>: Quiet menu bar capsule tracking Claude Code, Codex, Gemini CLI, Cursor, and Antigravity alongside 5h/7d quota rings and native desktop widgets.</li>',
        '<li><strong>GitHub Profile Cards & @2x Share Export</strong>: Render equal-height 500×312 light/dark SVGs locally with customizable agents, 7–180 day windows, 4 palettes, Bars/Heatmap styles, Active Streak mode, one-click @2x PNG export, and read-only Git connection diagnostics.</li>',
        '<li><strong>Native Bilingual Experience</strong>: Follows macOS language or switches live between English and Simplified Chinese across the app, SVG cards, docs, and website.</li>',
        '<li><strong>Local-First Privacy</strong>: All log parsing and rendering stay strictly on your Mac — zero prompts, code, or Git credentials ever leave your device.</li>'
      ].join(''),
      installTitle: 'First-Launch Note',
      installBody: 'Open the DMG and drag Tokenfield into Applications. Open-source builds are ad-hoc signed (not Apple notarized): verify the .sha256 if desired, then choose Open Anyway in System Settings → Privacy & Security.',
      footerCopy: 'Tokenfield · v1.0.0 Open Source',
      footerIssues: 'Issues & Feedback ↗',
      lbRaw: 'Full Size ↗',
      githubUrl: 'https://github.com/Lysandrazyq/tokenfield/blob/main/README.en.md',
      screens: {
        live: { title: 'Live Activity', caption: 'Track 5 AI coding tools at once · Zero prompt storage' },
        overview: { title: 'Overview & Ledger', caption: '5h/7d quotas and multi-currency subscriptions in one view' }
      },
      quotaStates: {
        normal: { sl: '76%', ll: '88%', sr: 'Resets 21:42', lr: 'Resets Mon 08:00', msg: 'Plenty of headroom across both rolling windows.' },
        waste: { sl: '38%', ll: '42%', sr: 'Resets in 45m', lr: 'Resets in 3h', msg: 'Unused quota remaining before reset — one gentle nudge per cycle.' },
        exhausted: { sl: 'Waiting', ll: '0%', sr: 'Follows 7d reset', lr: 'Resets Mon 08:00', msg: 'Weekly limit reached. You will be notified once it recovers.' }
      },
      capStates: {
        split: { cap: ['Editing', 'Running'], st: '2 active tasks', ti: 'Refining layout', mo: 'Antigravity · SwiftUI View' },
        single: { cap: ['Testing'], st: '1 active task', ti: 'Verifying alerts', mo: 'Codex · Running test suite' },
        idle: { cap: ['Tokenfield'], st: 'Idle', ti: 'No active tasks', mo: 'Menu bar updates live when a session starts' }
      },
      timerPrefix: 'Elapsed ',
      agentAction: (name) => `Switch to ${name} window ↗`
    }
  };

  // Glisse-inspired Liquid Glass Surface-Normal Displacement Map
  (function initLiquidGlass() {
    const feImg = document.getElementById('lgDispMap');
    if (!feImg) return;
    const size = 128;
    const canvas = document.createElement('canvas');
    canvas.width = size;
    canvas.height = size;
    const ctx = canvas.getContext('2d');
    if (!ctx) return;
    const img = ctx.createImageData(size, size);
    const d = img.data;
    const bezel = 0.24;
    for (let y = 0; y < size; y++) {
      for (let x = 0; x < size; x++) {
        const u = (x / (size - 1)) * 2 - 1;
        const v = (y / (size - 1)) * 2 - 1;
        const ex = Math.max(0, Math.abs(u) - (1 - bezel)) / bezel;
        const ey = Math.max(0, Math.abs(v) - (1 - bezel)) / bezel;
        const edge = Math.min(1, Math.hypot(ex, ey));
        const slope = edge > 0 ? Math.sin(edge * Math.PI * 0.5) * 0.88 : 0;
        const nx = edge > 0 ? Math.sign(u) * (ex / (edge + 1e-4)) * slope : 0;
        const ny = edge > 0 ? Math.sign(v) * (ey / (edge + 1e-4)) * slope : 0;
        const i = (y * size + x) * 4;
        d[i] = Math.round(128 + nx * 127);
        d[i + 1] = Math.round(128 + ny * 127);
        d[i + 2] = 128;
        d[i + 3] = 255;
      }
    }
    ctx.putImageData(img, 0, 0);
    feImg.setAttribute('href', canvas.toDataURL('image/png'));

    if (window.matchMedia('(hover: hover) and (pointer: fine)').matches) {
      window.addEventListener('pointermove', (e) => {
        const el = e.target.closest?.('.lg-glass');
        if (!el) return;
        const r = el.getBoundingClientRect();
        el.style.setProperty('--mx', `${((e.clientX - r.left) / r.width) * 100}%`);
        el.style.setProperty('--my', `${((e.clientY - r.top) / r.height) * 100}%`);
      }, { passive: true });
    }
  })();

  const root = document.documentElement;
  const themeToggle = document.getElementById('themeToggle');
  const langToggle = document.getElementById('langToggle');
  const brandIcon = document.getElementById('brandIcon');
  const specIcon = document.getElementById('specIcon');

  let currentLang = 'zh';
  let currentCardTheme = 'light';
  let currentQuotaKey = 'normal';
  let currentCapMode = 'split';
  let currentAgent = 'Antigravity';
  let activeIdx = 0;

  function syncCardTheme(theme) {
    currentCardTheme = theme;
    const dark = theme === 'dark';
    const langSuffix = currentLang === 'en' ? '-en' : '';
    const statsEl = document.getElementById('ghCardStatsPreview');
    const dailyEl = document.getElementById('ghCardDailyPreview');
    if (statsEl) statsEl.src = `assets/sample-stats${langSuffix}${dark ? '-dark' : ''}.svg?v=106`;
    if (dailyEl) dailyEl.src = `assets/sample-daily${langSuffix}${dark ? '-dark' : ''}.svg?v=106`;
    document.querySelectorAll('[data-cardtheme]').forEach((b) => {
      b.setAttribute('aria-pressed', String(b.dataset.cardtheme === theme));
    });
  }

  function setTheme(theme, save = false) {
    const dark = theme === 'dark';
    root.dataset.theme = theme;
    themeToggle?.setAttribute('aria-pressed', String(dark));
    const icon = dark ? 'assets/app-icon-dark.png?v=106' : 'assets/app-icon.png?v=106';
    if (brandIcon) brandIcon.src = icon;
    if (specIcon) specIcon.src = icon;
    syncCardTheme(theme);
    if (save) { try { localStorage.setItem('tf-web-theme', theme); } catch {} }
  }

  // 3D Coverflow Stage
  const order = ['live', 'overview'];
  const screenMedia = {
    live: { src: 'assets/mac-live-progress-web.jpg?v=106', raw: 'assets/mac-live-progress.jpg?v=106' },
    overview: { src: 'assets/mac-overview-web.jpg?v=106', raw: 'assets/mac-overview.jpg?v=106' }
  };

  const cfCards = Array.from(document.querySelectorAll('[data-cf]'));
  const dockBtns = Array.from(document.querySelectorAll('[data-screen]'));
  const captionEl = document.getElementById('showcaseCaption');
  const lightbox = document.getElementById('showcaseLightbox');
  const lightboxImg = document.getElementById('lightboxImg');
  const lightboxTitle = document.getElementById('lightboxTitle');
  const lightboxRaw = document.getElementById('lightboxRaw');

  function renderCoverflow() {
    cfCards.forEach((card) => {
      const idx = order.indexOf(card.dataset.cf);
      const diff = idx === activeIdx ? 0 : (idx > activeIdx ? 1 : -1);
      card.dataset.pos = String(diff);
    });
    const key = order[activeIdx];
    dockBtns.forEach((b) => b.setAttribute('aria-pressed', String(b.dataset.screen === key)));
    if (captionEl) captionEl.textContent = i18n[currentLang].screens[key].caption;
    if (lightbox?.open) syncLightbox();
  }

  function syncLightbox() {
    const key = order[activeIdx];
    const media = screenMedia[key];
    if (lightboxImg) lightboxImg.src = media.src;
    if (lightboxTitle) lightboxTitle.textContent = i18n[currentLang].screens[key].title;
    if (lightboxRaw) lightboxRaw.href = media.raw;
  }

  function stepScreen(delta) {
    activeIdx = (activeIdx + delta + order.length) % order.length;
    renderCoverflow();
  }

  cfCards.forEach((card) => {
    card.addEventListener('click', () => {
      const idx = order.indexOf(card.dataset.cf);
      if (idx === activeIdx) {
        syncLightbox();
        lightbox?.showModal();
      } else {
        activeIdx = idx;
        renderCoverflow();
      }
    });
  });

  dockBtns.forEach((b) => {
    b.addEventListener('click', () => {
      activeIdx = order.indexOf(b.dataset.screen);
      renderCoverflow();
    });
  });

  document.getElementById('cfPrev')?.addEventListener('click', () => stepScreen(-1));
  document.getElementById('cfNext')?.addEventListener('click', () => stepScreen(1));
  document.getElementById('zoomBtn')?.addEventListener('click', () => { syncLightbox(); lightbox?.showModal(); });
  document.getElementById('lightboxPrev')?.addEventListener('click', () => stepScreen(-1));
  document.getElementById('lightboxNext')?.addEventListener('click', () => stepScreen(1));
  document.getElementById('lightboxClose')?.addEventListener('click', () => lightbox?.close());
  lightbox?.addEventListener('click', (e) => { if (e.target === lightbox) lightbox.close(); });

  // Unified Playground Tabs
  const playTabs = Array.from(document.querySelectorAll('[data-play]'));
  const playPanels = Array.from(document.querySelectorAll('[data-panel]'));
  playTabs.forEach((tab) => {
    tab.addEventListener('click', () => {
      const target = tab.dataset.play;
      playTabs.forEach((t) => t.setAttribute('aria-selected', String(t === tab)));
      playPanels.forEach((p) => { p.hidden = p.dataset.panel !== target; });
    });
  });

  function bindChoices(name, onChange) {
    const btns = document.querySelectorAll(`[data-${name}]`);
    btns.forEach((btn) => {
      btn.addEventListener('click', () => {
        btns.forEach((b) => b.setAttribute('aria-pressed', String(b === btn)));
        onChange(btn.dataset[name]);
      });
    });
  }

  // Dual Arc SVG Ring
  function pt(deg) {
    const rad = deg * Math.PI / 180;
    return `${(28 + 21.5 * Math.cos(rad)).toFixed(2)} ${(28 + 21.5 * Math.sin(rad)).toFixed(2)}`;
  }
  const shortArc = `M ${pt(-142)} A 21.5 21.5 0 0 1 ${pt(-38)}`;
  const longArc = `M ${pt(188)} A 21.5 21.5 0 1 0 ${pt(-8)}`;
  function arc(d, p, tone) {
    const t = `<path d="${d}" stroke="var(--track)"></path>`;
    return p === 0 ? t : t + `<path d="${d}" stroke="${tone}" pathLength="1" stroke-dasharray="1" stroke-dashoffset="${1 - p}"></path>`;
  }
  function drawRing(name, s, l, tone = 'var(--accent)') {
    const el = document.querySelector(`[data-ring="${name}"]`);
    if (!el) return;
    el.innerHTML = `<g fill="none" stroke-width="4.2" stroke-linecap="round">${arc(shortArc, s, tone)}${arc(longArc, l, tone)}</g><rect x="24" y="24" width="8" height="8" rx="2" transform="rotate(45 28 28)" fill="currentColor" opacity=".6"></rect>`;
  }

  const quotaRatios = {
    normal: { s: 0.76, l: 0.88 },
    waste: { s: 0.38, l: 0.42 },
    exhausted: { s: 0, l: 0 }
  };
  function showQuota(k) {
    currentQuotaKey = k;
    const r = quotaRatios[k];
    const v = i18n[currentLang].quotaStates[k];
    const tone = k === 'exhausted' ? 'var(--danger)' : k === 'waste' ? 'var(--warning)' : 'var(--accent)';
    drawRing('lab-codex', r.s, r.l, tone);
    document.getElementById('labShort').textContent = v.sl;
    document.getElementById('labLong').textContent = v.ll;
    document.getElementById('labShortReset').textContent = v.sr;
    document.getElementById('labLongReset').textContent = v.lr;
    const al = document.getElementById('presetAlert');
    al.classList.toggle('warning', k === 'waste');
    al.classList.toggle('danger', k === 'exhausted');
    document.getElementById('presetAlertText').textContent = v.msg;
  }
  bindChoices('preset', showQuota);

  // Capsule Demo
  let elapsed = 84;
  const stageTimer = document.getElementById('stageTimer');
  function updateTimerText() {
    if (!stageTimer || stageTimer.hidden) return;
    stageTimer.textContent = `${i18n[currentLang].timerPrefix}${String(Math.floor(elapsed / 60)).padStart(2, '0')}:${String(elapsed % 60).padStart(2, '0')}`;
  }
  setInterval(() => {
    if (!stageTimer || stageTimer.hidden) return;
    elapsed++;
    updateTimerText();
  }, 1000);
  function showCapsule(m, resetElapsed = true) {
    currentCapMode = m;
    const s = i18n[currentLang].capStates[m];
    const idle = m === 'idle';
    document.getElementById('menubarCapsule').replaceChildren(...s.cap.map((t) => { const sp = document.createElement('span'); sp.textContent = t; return sp; }));
    const tag = document.getElementById('stageTag');
    tag.classList.toggle('idle', idle);
    tag.querySelector('.dot')?.classList.toggle('is-live', !idle);
    document.getElementById('stageState').textContent = s.st;
    document.getElementById('stageTitle').textContent = s.ti;
    document.getElementById('stageModule').textContent = s.mo;
    stageTimer.hidden = idle;
    if (resetElapsed) elapsed = 0;
    updateTimerText();
  }
  bindChoices('mode', (m) => showCapsule(m, true));
  bindChoices('agent', (name) => {
    currentAgent = name;
    document.getElementById('agentChoice').textContent = i18n[currentLang].agentAction(name);
  });

  // GitHub Cards Theme Preview
  bindChoices('cardtheme', syncCardTheme);

  // Currency
  const cny = [144.8, 136.3, 75.7];
  const rates = { CNY: 1, USD: 7.24, JPY: 0.047 };
  const sym = { CNY: '¥', USD: '$', JPY: 'JP¥' };
  const rows = document.querySelectorAll('#currencyRows dd');
  bindChoices('currency', (cur) => {
    const fmt = new Intl.NumberFormat('en-US', { minimumFractionDigits: cur === 'JPY' ? 0 : 2, maximumFractionDigits: cur === 'JPY' ? 0 : 2 });
    const conv = (v) => sym[cur] + fmt.format(v / rates[cur]);
    rows.forEach((dd, i) => { dd.textContent = conv(cny[i]); });
    document.getElementById('currencyTotal').textContent = conv(cny.reduce((a, b) => a + b, 0));
  });

  // Language Switcher
  function setLang(lang, save = false) {
    currentLang = lang === 'en' ? 'en' : 'zh';
    const dict = i18n[currentLang];
    root.lang = dict.htmlLang;
    document.title = dict.pageTitle;
    if (langToggle) langToggle.textContent = dict.langBtn;
    document.querySelectorAll('[data-i18n]').forEach((el) => {
      const key = el.dataset.i18n;
      if (dict[key] !== undefined) el.textContent = dict[key];
    });
    const cl = document.getElementById('changelogList');
    if (cl) cl.innerHTML = dict.changelogHTML;
    const ghNav = document.getElementById('githubNavLink');
    const ghSrc = document.getElementById('githubSrcLink');
    if (ghNav) ghNav.href = dict.githubUrl;
    if (ghSrc) ghSrc.href = dict.githubUrl;
    renderCoverflow();
    showQuota(currentQuotaKey);
    showCapsule(currentCapMode, false);
    document.getElementById('agentChoice').textContent = dict.agentAction(currentAgent);
    syncCardTheme(currentCardTheme);
    if (save) { try { localStorage.setItem('tf-web-lang', currentLang); } catch {} }
  }

  // Initialize theme + language (?lang=en takes priority over saved preference)
  let savedTheme = null;
  try { savedTheme = localStorage.getItem('tf-web-theme'); } catch {}
  setTheme(savedTheme === 'dark' || savedTheme === 'light' ? savedTheme : 'light');
  themeToggle?.addEventListener('click', () => setTheme(root.dataset.theme === 'dark' ? 'light' : 'dark', true));

  const urlLang = new URLSearchParams(window.location.search).get('lang');
  let savedLang = null;
  try { savedLang = localStorage.getItem('tf-web-lang'); } catch {}
  const initLang = urlLang === 'en' || urlLang === 'zh' ? urlLang : (savedLang === 'en' ? 'en' : 'zh');
  setLang(initLang, false);
  langToggle?.addEventListener('click', () => setLang(currentLang === 'zh' ? 'en' : 'zh', true));
})();
