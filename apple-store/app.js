/* NEXIUM — panel behaviour
   Screen router, activation gate, sheets, command palette, viewer. */

(() => {
  "use strict";

  const $ = (selector, root = document) => root.querySelector(selector);
  const $$ = (selector, root = document) => Array.from(root.querySelectorAll(selector));

  const KEY_STORE = "apple-store-key";
  const DEVICE_STORE = "apple-store-device";
  const PREFS_STORE = "apple-store-prefs";
  const LICENSE_STORE = "apple-store-license";
  const UDID_STORE = "apple-store-udid";
  const TERMS_STORE = "apple-store-terms";
  const DEMO_KEY = "NEXM-DEMO-2026-0001";
  const KEY_RE = /^NEXM-[A-Z0-9]{4}-[A-Z0-9]{4}-[A-Z0-9]{4}$/;
  const OFFLINE_GRACE = 72 * 60 * 60 * 1000;

  /* API origin. Same-origin by default; `?api=https://host` or
     window.NEXIUM_API_BASE points the panel at a server. A page opened from
     localhost with no explicit API is the local demo: it does not call the
     network, so the preview never shows a fake 404 or a cache warning. */
  const API_ORIGIN = (() => {
    try {
      const override = new URLSearchParams(location.search).get("api") || window.NEXIUM_API_BASE || "";
      return String(override).replace(/\/+$/, "");
    } catch (error) {
      return "";
    }
  })();
  const LOCAL_HOSTS = ["", "127.0.0.1", "localhost", "::1"];
  const LOCAL_MODE =
    !API_ORIGIN &&
    (LOCAL_HOSTS.includes(location.hostname) || location.protocol === "file:");

  function apiUrl(path) {
    return `${API_ORIGIN}${path}`;
  }
  const LICENSE_LABEL = {
    active: "Activa",
    unbound: "Sin asignar",
    device_mismatch: "Otro dispositivo",
    expired: "Caducada",
    invalid: "Inválida",
    offline: "Sin conexión",
    checking: "Verificando",
  };

  const phone = $("#phone");
  const screens = new Map($$(".screen").map((screen) => [screen.dataset.view, screen]));
  const scrim = $("#scrim");
  const toastEl = $("#toast");
  const toastText = $("#toast-text");

  /* Consent gate, hoisted: key insertion is refused until the terms of the
     rendered version are accepted on this device. */
  function termsVersion() {
    const gate = document.querySelector("#terms-gate");
    return gate?.dataset.termsVersion || "";
  }

  function termsAccepted() {
    const version = termsVersion();
    if (!version) return true;
    try {
      return localStorage.getItem(TERMS_STORE) === version;
    } catch (error) {
      return false;
    }
  }

  function termsBlocked() {
    if (termsAccepted()) return false;
    showKeyError("Acepta los términos y condiciones primero.");
    document.querySelector("#terms-gate")?.scrollIntoView({ behavior: "smooth", block: "center" });
    haptic();
    return true;
  }

  let activated = false;
  let currentView = null;
  let activeKey = "";
  let toastTimer = 0;
  let openSheetEl = null;
  let paletteOpen = false;
  let paletteIndex = 0;
  let paletteResults = [];
  let autoRotate = false;
  let currentRange = 14;
  let license = { status: "checking", online: true };
  let deviceId = "";
  let prefs = { motion: true, haptics: true, contrast: false };
  let backgroundApi = null;
  let audioCtx = null;

  /* ── storage ───────────────────────────────────────────── */

  function readKey() {
    try {
      return localStorage.getItem(KEY_STORE);
    } catch (error) {
      return null;
    }
  }

  function writeKey(key) {
    try {
      if (key) localStorage.setItem(KEY_STORE, key);
      else localStorage.removeItem(KEY_STORE);
    } catch (error) {
      /* storage is optional */
    }
  }

  /* ── device + preferences ─────────────────────────────── */

  function ensureDeviceId() {
    try {
      let id = localStorage.getItem(DEVICE_STORE);
      if (id && /^[a-z0-9-]{8,64}$/i.test(id)) return id;
      id =
        (window.crypto && typeof window.crypto.randomUUID === "function" && window.crypto.randomUUID()) ||
        `dev-${Date.now().toString(36)}-${Math.random().toString(36).slice(2, 10)}`;
      localStorage.setItem(DEVICE_STORE, id);
      return id;
    } catch (error) {
      return "dev-sin-storage";
    }
  }

  function ensureUDID() {
    try {
      const stored = localStorage.getItem(UDID_STORE);
      if (stored && /^[A-Z0-9-]{8,64}$/.test(stored)) return stored;
      const seed = ensureDeviceId().toUpperCase().replace(/[^A-Z0-9-]/g, "");
      const value = seed.length >= 8 ? seed.slice(0, 64) : `WEB-${seed}-0001`;
      localStorage.setItem(UDID_STORE, value);
      return value;
    } catch (error) {
      return "WEB-SIN-STORAGE-0001";
    }
  }

  function writeUDID(value) {
    try {
      localStorage.setItem(UDID_STORE, value);
    } catch (error) {
      /* storage is optional */
    }
  }

  function readPrefs() {
    try {
      const raw = localStorage.getItem(PREFS_STORE);
      if (!raw) return { motion: true, haptics: true, contrast: false };
      const data = JSON.parse(raw);
      return {
        motion: data.motion !== false,
        haptics: data.haptics !== false,
        contrast: data.contrast === true,
      };
    } catch (error) {
      return { motion: true, haptics: true, contrast: false };
    }
  }

  function savePrefs() {
    try {
      localStorage.setItem(PREFS_STORE, JSON.stringify(prefs));
    } catch (error) {
      /* storage is optional */
    }
  }

  function applyPrefs() {
    const root = document.documentElement;
    root.dataset.motion = prefs.motion ? "on" : "off";
    root.dataset.contrast = prefs.contrast ? "high" : "normal";
    $$(".switch[data-setting]").forEach((button) => {
      const name = button.dataset.setting;
      button.setAttribute("aria-checked", String(Boolean(prefs[name])));
    });
  }

  function deviceLabel() {
    const ua = navigator.userAgent;
    if (/iPhone/.test(ua)) return "iPhone";
    if (/iPad/.test(ua)) return "iPad";
    if (/Android/.test(ua)) return "Android";
    return "Escritorio";
  }

  function storageSize() {
    let bytes = 0;
    try {
      for (let index = 0; index < localStorage.length; index += 1) {
        const key = localStorage.key(index) || "";
        bytes += key.length + (localStorage.getItem(key) || "").length;
      }
    } catch (error) {
      return "—";
    }
    if (bytes < 1024) return `${bytes} B`;
    return `${(bytes / 1024).toFixed(1)} KB`;
  }

  function fmtDate(value) {
    if (!value) return "—";
    const date = new Date(String(value).length <= 10 ? `${value}T00:00:00` : value);
    if (Number.isNaN(date.getTime())) return "—";
    return date.toLocaleDateString("es-ES", { day: "2-digit", month: "short", year: "numeric" });
  }

  function haptic() {
    if (!prefs.haptics) return;
    if (navigator.vibrate) navigator.vibrate(6);
    try {
      const Ctx = window.AudioContext || window.webkitAudioContext;
      if (!Ctx) return;
      audioCtx = audioCtx || new Ctx();
      if (audioCtx.state === "suspended") audioCtx.resume();
      const now = audioCtx.currentTime;
      const osc = audioCtx.createOscillator();
      const gain = audioCtx.createGain();
      osc.type = "sine";
      osc.frequency.value = 1320;
      gain.gain.setValueAtTime(0.0001, now);
      gain.gain.exponentialRampToValueAtTime(0.02, now + 0.004);
      gain.gain.exponentialRampToValueAtTime(0.0001, now + 0.055);
      osc.connect(gain).connect(audioCtx.destination);
      osc.start(now);
      osc.stop(now + 0.06);
    } catch (error) {
      /* audio is optional */
    }
  }

  /* ── key formatting ────────────────────────────────────── */

  function normalizeKey(value) {
    let raw = String(value || "").toUpperCase().replace(/[^A-Z0-9]/g, "");
    if (raw.startsWith("APST") || raw.startsWith("NEXM")) raw = raw.slice(4);
    raw = raw.slice(0, 12);
    const groups = [];
    for (let index = 0; index < raw.length; index += 4) {
      groups.push(raw.slice(index, index + 4));
    }
    return `NEXM-${groups.join("-")}`;
  }

  function formatTyping(value) {
    const key = normalizeKey(value);
    return key === "NEXM-" ? "" : key;
  }

  function applyKey(key) {
    if (!key) return;
    activated = true;
    activeKey = key;
    document.documentElement.dataset.activated = "true";
    const last = key.slice(-4);
    const chip = $("#key-chip-text");
    if (chip) chip.textContent = `KEY ···· ${last}`;
    const display = $("#key-display-value");
    if (display) display.textContent = key;
    const input = $("#key-input");
    if (input && !input.value) input.value = key;
    renderLicense();
  }

  function clearKey() {
    activated = false;
    activeKey = "";
    writeKey(null);
    clearLicenseCache();
    document.documentElement.dataset.activated = "false";
    const input = $("#key-input");
    if (input) input.value = "";
    const chip = $("#key-chip-text");
    if (chip) chip.textContent = "KEY ···· 0000";
    const display = $("#key-display-value");
    if (display) display.textContent = "NEXM-••••-••••-0000";
    renderLicense();
  }

  /* ── licencia (servidor) ──────────────────────────────── */

  function daysLeft(iso) {
    if (!iso) return null;
    const date = new Date(String(iso).length <= 10 ? `${iso}T00:00:00` : iso);
    if (Number.isNaN(date.getTime())) return null;
    const today = new Date();
    const start = new Date(today.getFullYear(), today.getMonth(), today.getDate());
    return Math.ceil((date.getTime() - start.getTime()) / 86400000);
  }

  function renderLicense() {
    const status = license.online === false ? "offline" : license.status || "checking";
    const label = LICENSE_LABEL[status] || "Verificando";

    const tag = $("#license-status");
    if (tag) {
      tag.textContent = label;
      tag.classList.toggle("tag--cyan", status === "active");
      tag.classList.toggle("tag--warn", status === "unbound" || status === "checking");
      tag.classList.toggle("tag--off", status === "device_mismatch" || status === "expired" || status === "invalid" || status === "offline");
    }

    const dot = $("#license-dot");
    if (dot) {
      dot.classList.toggle("is-warn", status === "unbound" || status === "checking" || status === "offline");
      dot.classList.toggle("is-off", status === "device_mismatch" || status === "expired" || status === "invalid");
    }

    const plan = $("#license-plan");
    if (plan) {
      const left = daysLeft(license.expires);
      const name = license.plan || "Premium";
      plan.textContent = left === null ? `${name} · 90 días` : `${name} · ${Math.max(0, left)} días restantes`;
    }

    const keyValue = activeKey || "NEXM-••••-••••-0000";
    const settingsKey = $("#settings-key-value");
    if (settingsKey) settingsKey.textContent = keyValue;
    const display = $("#key-display-value");
    if (display && activeKey) display.textContent = keyValue;

    const device = $("#license-device");
    if (device) {
      device.textContent =
        status === "active"
          ? license.label || deviceLabel()
          : status === "unbound"
            ? "Sin asignar"
            : status === "offline"
              ? deviceLabel()
              : "—";
    }

    const since = $("#license-since");
    if (since) since.textContent = fmtDate(license.activatedAt);

    const expires = $("#license-expires");
    if (expires) expires.textContent = fmtDate(license.expires) === "—" ? "—" : fmtDate(license.expires);

    const net = $("#settings-net");
    const netDot = $("#settings-net-dot");
    const online = license.online !== false;
    if (net) {
      net.textContent = online ? `Servidor en línea · ${location.host || "local"}` : "Modo local · sin servidor";
    }
    if (netDot) {
      netDot.classList.toggle("is-off", !online);
      netDot.classList.toggle("is-warn", online && status === "device_mismatch");
    }

    const storage = $("#settings-storage");
    if (storage) storage.textContent = storageSize();

    const diagLicense = $("#diag-license");
    if (diagLicense) diagLicense.textContent = status === "active" ? "ACTIVA" : label.toUpperCase();
    const diagServer = $("#diag-server");
    if (diagServer) diagServer.textContent = online ? "EN LÍNEA" : "LOCAL";
    const diagStore = $("#diag-store");
    if (diagStore) diagStore.textContent = storageSize();
    const diagSync = $("#settings-sync");
    if (diagSync) {
      const clock = new Date().toLocaleTimeString("es-ES", { hour: "2-digit", minute: "2-digit" });
      diagSync.textContent = `SINC ${clock}`;
    }

    const licSignal = $("#diag-license-signal");
    if (licSignal) licSignal.dataset.lit = status === "active" ? "5" : status === "offline" ? "2" : "3";
    const srvSignal = $("#diag-server-signal");
    if (srvSignal) srvSignal.dataset.lit = online ? "5" : "1";
    const storeSignal = $("#diag-store-signal");
    if (storeSignal) storeSignal.dataset.lit = "4";
  }

  async function readLicense(key) {
    if (LOCAL_MODE) return { status: "offline", online: false, local: true };
    try {
      const response = await fetch(
        apiUrl(`/api/license?key=${encodeURIComponent(key)}&device=${encodeURIComponent(deviceId)}&udid=${encodeURIComponent(ensureUDID())}`),
        { headers: { Accept: "application/json" }, cache: "no-store" }
      );
      if (!response.ok) throw new Error(`HTTP ${response.status}`);
      return { ...(await response.json()), online: true };
    } catch (error) {
      logEvent("feed", `Licencia: ${error.message || "sin respuesta"}`);
      return { status: "offline", online: false };
    }
  }

  function readLicenseCache() {
    try {
      const raw = localStorage.getItem(LICENSE_STORE);
      if (!raw) return null;
      const data = JSON.parse(raw);
      if (!data || !data.key || !data.verifiedAt) return null;
      return data;
    } catch (error) {
      return null;
    }
  }

  function freshLicenseCache(key) {
    const data = readLicenseCache();
    if (!data || data.key !== key) return null;
    if (Date.now() - data.verifiedAt > OFFLINE_GRACE) return null;
    if (daysLeft(data.expires) !== null && daysLeft(data.expires) <= 0) return null;
    return data;
  }

  function writeLicenseCache(key, state) {
    if (!key || !state || !state.ok) return;
    try {
      localStorage.setItem(
        LICENSE_STORE,
        JSON.stringify({
          key,
          plan: state.plan || "Premium",
          expires: state.expires || "",
          activatedAt: state.activatedAt || "",
          label: state.label || "",
          verifiedAt: Date.now(),
        })
      );
    } catch (error) {
      /* storage is optional */
    }
  }

  function clearLicenseCache() {
    try {
      localStorage.removeItem(LICENSE_STORE);
    } catch (error) {
      /* storage is optional */
    }
  }

  async function postLicense(action, key) {
    if (LOCAL_MODE) {
      return { ok: false, status: "offline", online: false, local: true, detail: "Modo local: sin servidor de licencias." };
    }
    try {
      const response = await fetch(apiUrl("/api/license"), {
        method: "POST",
        headers: { "Content-Type": "application/json", Accept: "application/json" },
        body: JSON.stringify({
          action,
          key,
          device: deviceId,
          udid: ensureUDID(),
          label: deviceLabel(),
        }),
      });
      return { ...(await response.json()), online: true };
    } catch (error) {
      logEvent("feed", `Key: ${error.message || "servidor sin conexión"}`);
      return { ok: false, status: "offline", online: false, detail: "Servidor sin conexión." };
    }
  }

  async function refreshLicense(key) {
    if (!key) return license;
    license = { status: "checking", online: true };
    let state = await readLicense(key);
    if (state.online && state.status === "unbound") {
      state = await postLicense("activate", key);
    }

    if (!state.online) {
      const cached = freshLicenseCache(key);
      if (cached) {
        license = { ...cached, status: "active", online: false };
        renderLicense();
        return { ...license, ok: true };
      }
      license = { status: "offline", online: false, detail: "Sin conexión. No se pudo verificar la key." };
      renderLicense();
      return { ...license, ok: false };
    }

    if (state.ok) writeLicenseCache(key, state);
    license = state;
    renderLicense();
    return state;
  }

  /* ── toast ─────────────────────────────────────────────── */

  function toast(message) {
    if (!toastEl || !toastText) return;
    toastText.textContent = message;
    toastEl.classList.add("is-visible");
    clearTimeout(toastTimer);
    toastTimer = window.setTimeout(() => toastEl.classList.remove("is-visible"), 2800);
  }

  /* ── router ────────────────────────────────────────────── */

  function show(view, options = {}) {
    if (view === "model") view = "home";
    let target = screens.has(view) ? view : "home";
    if (!activated && target !== "activate") target = "activate";

    screens.forEach((screen, name) => {
      const on = name === target;
      screen.classList.toggle("is-active", on);
      screen.setAttribute("aria-hidden", String(!on));
    });

    phone.dataset.screen = target;
    currentView = target;

    const active = screens.get(target);
    if (active) active.scrollTop = 0;

    const dockTarget = target === "panel" ? "home" : target;

    $$(".dock__item").forEach((item) => {
      const on = item.dataset.nav === dockTarget;
      item.classList.toggle("is-active", on);
      if (on) item.setAttribute("aria-current", "page");
      else item.removeAttribute("aria-current");
    });

    if (!options.silent) {
      history.replaceState(null, "", `#${target}`);
    }

    if (target === "stats") {
      animateCounts();
      renderBars(currentRange);
    }

    if (target === "settings") {
      syncSettingsPlayer(readPlayer() || { uid: playerUid, region: playerRegion });
      renderLogs();
    }

    if (target === "model") {
      armViewer();
    }
  }

  /* ── clock + greeting ──────────────────────────────────── */

  function updateClock() {
    const clock = $("#clock");
    if (!clock) return;
    const now = new Date();
    clock.textContent = now.toLocaleTimeString("es-ES", {
      hour: "2-digit",
      minute: "2-digit",
      hour12: false,
    });
  }

  function updateGreeting() {
    const greeting = $("#greeting");
    if (!greeting) return;
    const hour = new Date().getHours();
    greeting.textContent =
      hour < 6 ? "Buenas noches" : hour < 12 ? "Buenos días" : hour < 20 ? "Buenas tardes" : "Buenas noches";
  }

  /* ── counters + chart ──────────────────────────────────── */

  function animateCounts() {
    const nodes = $$("[data-count]");
    const start = performance.now();
    const duration = 950;

    nodes.forEach((node) => {
      const target = Number.parseFloat(node.dataset.count || "0");
      const decimals = Number.parseInt(node.dataset.decimals || "0", 10);
      const from = 0;

      function frame(now) {
        const progress = Math.min(1, (now - start) / duration);
        const eased = 1 - Math.pow(1 - progress, 3);
        const value = from + (target - from) * eased;
        node.textContent =
          decimals > 0
            ? value.toFixed(decimals)
            : Math.round(value).toLocaleString("es-ES");
        if (progress < 1) requestAnimationFrame(frame);
      }

      requestAnimationFrame(frame);
    });
  }

  function renderBars(days) {
    const bars = $("#bars");
    const range = $("#chart-range");
    if (!bars) return;

    const heights = Array.from({ length: days }, (_, index) => {
      const wave = Math.abs(Math.sin(index * 1.37 + 0.55));
      const ramp = 0.72 + (index / Math.max(1, days - 1)) * 0.28;
      return Math.round(24 + wave * 68 * ramp);
    });

    bars.innerHTML = heights.map((height) => `<span style="--h:${height}%"></span>`).join("");

    if (range) range.textContent = `Últimos ${days} días`;

    const axis = $(".chart-card__axis");
    if (axis) {
      const labels = axis.querySelectorAll("span");
      if (labels.length === 3) {
        labels[0].textContent = "01";
        labels[1].textContent = String(Math.ceil(days / 2)).padStart(2, "0");
        labels[2].textContent = String(days).padStart(2, "0");
      }
    }
  }

  /* ── sheets + palette ──────────────────────────────────── */

  function openSheet(id) {
    closePalette();
    const sheet = document.getElementById(id);
    if (!sheet) return;

    if (openSheetEl && openSheetEl !== sheet) {
      openSheetEl.classList.remove("is-open");
      openSheetEl.setAttribute("aria-hidden", "true");
    }

    openSheetEl = sheet;
    scrim.hidden = false;
    sheet.setAttribute("aria-hidden", "false");

    requestAnimationFrame(() => {
      scrim.classList.add("is-open");
      sheet.classList.add("is-open");
    });
  }

  function closeSheets() {
    if (!openSheetEl) return;

    const sheet = openSheetEl;
    openSheetEl = null;
    sheet.classList.remove("is-open");
    sheet.setAttribute("aria-hidden", "true");
    scrim.classList.remove("is-open");

    window.setTimeout(() => {
      if (!openSheetEl) scrim.hidden = true;
    }, 320);
  }

  function openPalette() {
    const palette = $("#palette");
    if (!palette) return;

    closeSheets();
    palette.hidden = false;
    paletteOpen = true;
    renderPalette("");
    requestAnimationFrame(() => {
      palette.classList.add("is-open");
      const input = $("#palette-input");
      if (input) {
        input.value = "";
        input.focus();
      }
    });
  }

  function closePalette() {
    if (!paletteOpen) return;
    const palette = $("#palette");
    palette.classList.remove("is-open");
    paletteOpen = false;
    paletteIndex = 0;
    window.setTimeout(() => {
      if (!paletteOpen) palette.hidden = true;
    }, 220);
  }

  const commands = [
    { label: "Visor 3D · Bunny Bundle", hint: "Inicio", icon: "i-spark", view: "home" },
    { label: "Tu panel", hint: "Resumen", icon: "i-home", view: "panel" },
    { label: "Estadísticas", hint: "Panel", icon: "i-chart", view: "stats" },
    { label: "Store", hint: "Catálogo", icon: "i-bag", view: "store" },
    { label: "Agresivos", hint: "Packs", icon: "i-flame", view: "agresivos" },
    { label: "Redes sociales", hint: "Comunidad", icon: "i-users", view: "social" },
    { label: "Tutoriales", hint: "Academia", icon: "i-book", view: "tutoriales" },
    { label: "Noticias", hint: "Feed", icon: "i-news", view: "noticias" },
    { label: "Ajustes", hint: "Sistema", icon: "i-gear", view: "settings" },
    { label: "Tu key", hint: "Licencia", icon: "i-key", action: "key" },
    { label: "Activar con Atajos", hint: "iOS", icon: "i-shortcuts", action: "shortcut" },
    { label: "Desactivar key", hint: "Salir", icon: "i-close", action: "deactivate" },
  ];

  function renderPalette(query) {
    const list = $("#palette-list");
    if (!list) return;

    const needle = query.trim().toLowerCase();
    paletteResults = commands.filter((command) => {
      if (!needle) return true;
      return `${command.label} ${command.hint}`.toLowerCase().includes(needle);
    });

    paletteIndex = Math.min(paletteIndex, Math.max(0, paletteResults.length - 1));

    list.innerHTML = paletteResults
      .map((command, index) => {
        const selected = index === paletteIndex ? " is-selected" : "";
        return `<li class="${selected.trim()}" data-index="${index}">
          <svg class="icon" aria-hidden="true"><use href="#${command.icon}"></use></svg>
          <span>${command.label}</span>
          <small>${command.hint}</small>
        </li>`;
      })
      .join("");

    if (!paletteResults.length) {
      list.innerHTML = '<li class="is-empty"><span>Sin resultados</span></li>';
    }
  }

  function runCommand(command) {
    if (!command) return;
    closePalette();

    if (command.view) {
      show(command.view);
      return;
    }

    if (command.action === "key") openSheet("key-sheet");
    if (command.action === "shortcut") openSheet("shortcut-sheet");
    if (command.action === "deactivate") deactivateKey();
  }

  /* ── activation ────────────────────────────────────────── */

  function showKeyError(message) {
    const error = $("#key-error");
    const field = $(".key-field");
    if (error) {
      error.textContent = message;
      error.hidden = false;
    }
    if (field) {
      field.classList.add("is-invalid");
      window.setTimeout(() => field.classList.remove("is-invalid"), 600);
    }
  }

  function clearKeyError() {
    const error = $("#key-error");
    const field = $(".key-field");
    if (error) error.hidden = true;
    if (field) field.classList.remove("is-invalid");
  }

  async function submitKey(key) {
    const button = $("#activate-btn");
    const label = button ? button.querySelector("span") : null;
    const previous = label ? label.textContent : "";
    const started = performance.now();

    if (label) label.textContent = "Verificando…";
    if (button) button.disabled = true;

    const state = await postLicense("activate", key);

    const elapsed = performance.now() - started;
    if (elapsed < 620) await new Promise((resolve) => window.setTimeout(resolve, 620 - elapsed));

    if (label) label.textContent = previous;
    if (button) button.disabled = false;

    license = state;

    if (!state.online) {
      showKeyError("Sin conexión. No se pudo verificar la key.");
      logEvent("key", "Sin conexión al verificar la key.");
      return;
    }

    if (!state.ok) {
      if (state.status === "device_mismatch") {
        showKeyError("Key activa en otro dispositivo. Libérala desde ese equipo.");
      } else if (state.status === "expired") {
        showKeyError("Esta key caducó. Pide una nueva.");
      } else {
        showKeyError("Key no reconocida. Revisa los 12 caracteres.");
      }
      logEvent("key", `Activación rechazada · ${state.status || "desconocido"}`);
      renderLicense();
      return;
    }

    writeLicenseCache(key, state);
    applyKey(key);
    writeKey(key);
    show("home");
    toast("Key verificada. Bienvenido.");
  }

  function deactivateKey() {
    const key = readKey() || activeKey;
    if (key) postLicense("release", key);
    license = { status: "unbound", online: license.online !== false };
    clearKey();
    closeSheets();
    show("activate");
    const button = $("#activate-btn");
    if (button) button.disabled = false;
    toast("Key liberada de este dispositivo.");
  }

  function resumeFromShortcut() {
    const stored = readKey();
    if (!stored || activated) return;
    // Atajos writes the key straight into storage: consent still comes first.
    if (!termsAccepted()) {
      show("activate", { silent: true });
      termsBlocked();
      return;
    }
    const key = normalizeKey(stored);
    if (!KEY_RE.test(key)) return;
    applyKey(key);
    show("home");
    refreshLicense(key);
    toast("Key recibida desde Atajos.");
  }

  /* ── jugador · API Free Fire ──────────────────────────── */

  const PLAYER_STORE = "apple-store-player";
  const PLAYER_DEFAULT = { uid: "2579249340", region: "BD" };
  const PLAYER_TTL = 240000;

  let playerUid = PLAYER_DEFAULT.uid;
  let playerRegion = PLAYER_DEFAULT.region;
  let playerBusy = false;

  function readPlayer() {
    try {
      const raw = localStorage.getItem(PLAYER_STORE);
      if (!raw) return null;
      const data = JSON.parse(raw);
      if (!data || !data.uid) return null;
      return data;
    } catch (error) {
      return null;
    }
  }

  function writePlayer(data) {
    try {
      localStorage.setItem(PLAYER_STORE, JSON.stringify(data));
    } catch (error) {
      /* storage is optional */
    }
  }

  function fmtInt(value) {
    const number = Number(value);
    if (!Number.isFinite(number) || number <= 0) return "0";
    const rounded = Math.round(number);
    try {
      return new Intl.NumberFormat("es-ES", { useGrouping: "always" }).format(rounded);
    } catch (error) {
      return new Intl.NumberFormat("es-ES").format(rounded);
    }
  }

  function fmtCompact(value) {
    const number = Number(value);
    if (!Number.isFinite(number) || number <= 0) return "0";
    if (number < 1000) return String(Math.round(number));
    if (number < 1000000) {
      const thousands = number / 1000;
      return `${thousands >= 100 ? Math.round(thousands) : thousands.toFixed(1).replace(/\.0$/, "")}K`;
    }
    return `${(number / 1000000).toFixed(1).replace(/\.0$/, "")}M`;
  }

  function rankName(rank) {
    const value = Number(rank) || 0;
    if (value >= 300) return "HEROICO";
    if (value >= 241) return "GRAN MAESTRO";
    if (value >= 201) return "MAESTRO";
    if (value >= 161) return "DIAMANTE";
    if (value >= 121) return "PLATINO";
    if (value >= 81) return "ORO";
    if (value >= 41) return "PLATA";
    if (value >= 1) return "BRONCE";
    return "—";
  }

  function rankTier(rank) {
    const value = Number(rank) || 0;
    if (value >= 300) return "heroico";
    if (value >= 241) return "gran-maestro";
    if (value >= 201) return "maestro";
    if (value >= 161) return "diamante";
    if (value >= 121) return "platino";
    if (value >= 81) return "oro";
    if (value >= 41) return "plata";
    return "bronce";
  }

  function timeAgo(ts) {
    const delta = Math.max(0, Date.now() - Number(ts || 0));
    const minutes = Math.floor(delta / 60000);
    if (minutes < 1) return "AHORA";
    if (minutes < 60) return `HACE ${minutes} MIN`;
    const hours = Math.floor(minutes / 60);
    if (hours < 24) return `HACE ${hours} H`;
    return `HACE ${Math.floor(hours / 24)} D`;
  }

  function setImg(id, url) {
    const image = document.getElementById(id);
    if (!image || !url) return;
    if (image.dataset.src === url) return;
    image.dataset.src = url;
    image.src = url;
  }

  function paintBanner(url) {
    const avatar = $("#player-avatar");
    const image = $("#player-banner");
    if (!avatar || !image || !url) return;
    avatar.classList.remove("is-loaded");
    image.addEventListener(
      "load",
      () => avatar.classList.add("is-loaded"),
      { once: true }
    );
    image.src = url;
  }

  function renderPlayer(data) {
    if (!data) return;
    const sheet = $("#player-sheet");
    if (sheet) sheet.classList.remove("is-loading");

    const name = $("#player-name");
    if (name) name.textContent = data.name || `UID ${data.uid}`;
    const uid = $("#player-uid");
    if (uid) uid.textContent = data.uid || "—";
    const level = $("#player-level");
    if (level) level.textContent = data.level ? String(data.level) : "—";
    const ring = $("#player-level-ring");
    if (ring) ring.style.setProperty("--pct", String(Math.min(100, Number(data.level) || 0)));
    const region = $("#player-region-badge");
    if (region) region.textContent = data.region || playerRegion;

    const rank = $("#player-rank");
    if (rank) rank.textContent = rankName(data.rank);
    const rankIcon = $("#player-rank-icon");
    if (rankIcon) rankIcon.src = `assets/ranks/${rankTier(data.rank)}.png`;
    const rp = $("#player-rp");
    if (rp) rp.textContent = data.rankingPoints ? fmtInt(data.rankingPoints) : "—";
    const likes = $("#player-likes");
    if (likes) likes.textContent = data.liked ? fmtInt(data.liked) : "—";
    const kd = $("#player-kd");
    if (kd) kd.textContent = data.career && data.career.kd ? String(data.career.kd) : "—";

    const clan = data.clan || {};
    const clanName = $("#player-clan");
    if (clanName) clanName.textContent = clan.name || "SIN CLAN";
    const clanMeta = $("#player-clan-meta");
    if (clanMeta) {
      clanMeta.textContent = clan.name
        ? `${clan.members || 0}/${clan.capacity || 0} MIEMBROS${clan.captain ? ` · CAP. ${clan.captain}` : ""}`
        : "SIN CLAN ASIGNADO";
    }
    const clanLevel = $("#player-clan-level");
    if (clanLevel) clanLevel.textContent = clan.level ? String(clan.level) : "—";

    paintBanner(
      LOCAL_MODE
        ? ""
        : apiUrl(`/api/banner?uid=${encodeURIComponent(data.uid || playerUid)}&region=${encodeURIComponent(data.region || playerRegion)}`)
    );

    const bannerUrl = LOCAL_MODE
      ? ""
      : apiUrl(`/api/banner?uid=${encodeURIComponent(data.uid || playerUid)}&region=${encodeURIComponent(data.region || playerRegion)}`);
    setImg("pan-avatar", bannerUrl);

    const panName = $("#pan-name");
    if (panName) panName.textContent = data.name || "—";
    const panUid = $("#pan-uid");
    if (panUid) panUid.textContent = data.uid || "—";
    const panLevel = $("#pan-level");
    if (panLevel) panLevel.textContent = data.level ? String(data.level) : "—";
    const panRank = $("#pan-rank");
    if (panRank) panRank.textContent = rankName(data.rank);

    const stamp = $("#player-stamp");
    if (stamp) stamp.textContent = timeAgo(data.cachedAt || Date.now());

    const formUid = $("#player-uid-input");
    if (formUid) formUid.value = data.uid || playerUid;
    const formRegion = $("#player-region-input");
    if (formRegion) formRegion.value = data.region || playerRegion;

    writePlayer({ ...data, cachedAt: Date.now() });
    renderStatsScreen(data);
    syncSettingsPlayer(data);
  }

  function rankLabel(rank, points) {
    const base = rankName(rank);
    if (base !== "HEROICO") return base;
    const p = Number(points) || 0;
    const division = p >= 6000 ? "I" : p >= 4500 ? "II" : p >= 3000 ? "III" : p >= 1500 ? "IV" : "V";
    return `${base} ${division}`;
  }

  const RADAR_AXES = [
    [120, 28],
    [199.67, 74],
    [199.67, 166],
    [120, 212],
    [40.33, 166],
    [40.33, 74]
  ];
  const SVG_NS = "http://www.w3.org/2000/svg";

  function buildCombatTicks() {
    const group = $("#combat-ticks");
    if (!group || group.childElementCount) return;
    for (let index = 0; index < 24; index += 1) {
      const angle = (index / 24) * Math.PI * 2;
      const inner = index % 6 === 0 ? 42 : 45;
      const line = document.createElementNS(SVG_NS, "line");
      line.setAttribute("x1", (60 + Math.cos(angle) * inner).toFixed(2));
      line.setAttribute("y1", (60 + Math.sin(angle) * inner).toFixed(2));
      line.setAttribute("x2", (60 + Math.cos(angle) * 48).toFixed(2));
      line.setAttribute("y2", (60 + Math.sin(angle) * 48).toFixed(2));
      group.appendChild(line);
    }
  }

  function paintRadar(values) {
    const shape = $("#radar-shape");
    const dots = $("#radar-dots");
    if (!shape || !dots) return;
    while (dots.childElementCount < values.length) {
      dots.appendChild(document.createElementNS(SVG_NS, "circle"));
    }
    const points = values.map((value, index) => {
      const ratio = Math.min(1, Math.max(0.02, Number(value) || 0));
      const [ax, ay] = RADAR_AXES[index];
      const x = 120 + (ax - 120) * ratio;
      const y = 120 + (ay - 120) * ratio;
      const dot = dots.children[index];
      if (dot) {
        dot.setAttribute("cx", x.toFixed(2));
        dot.setAttribute("cy", y.toFixed(2));
        dot.setAttribute("r", "2.2");
      }
      return `${x.toFixed(2)},${y.toFixed(2)}`;
    });
    shape.setAttribute("points", points.join(" "));
  }

  function setBar(id, pct) {
    const node = document.getElementById(id);
    if (!node) return;
    node.style.setProperty("width", `${Math.min(100, Math.max(0, pct)).toFixed(1)}%`);
  }

  function renderStatsScreen(data) {
    const career = data.career || {};
    const matches = Number(career.matches) || 0;
    const damage = Number(career.damage) || 0;
    const brPts = Number(data.rankingPoints) || 0;
    const csPts = Number(data.csRankingPoints) || 0;
    const brPct = Math.min(99, Math.max(0, (brPts % 5000) / 50));
    const csPct = Math.min(99, Math.max(0, (csPts % 500) / 5));
    const season = data.seasonId ? `S${data.seasonId}` : "S\u2014";
    const level = Number(data.level) || 0;

    const map = {
      "stat-uid": data.uid || "\u2014",
      "stat-name": data.name || "\u2014",
      "stat-region": data.region || "\u2014",
      "stat-region-row": data.region || "\u2014",
      "stat-region-account": data.region || "\u2014",
      "stat-level": data.level ? String(data.level) : "\u2014",
      "stat-level-bar": data.level ? String(data.level) : "\u2014",
      "stat-season": season,
      "stat-season-hud": season,
      "stat-season-br": season,
      "stat-season-cs": season,
      "stat-clan": (data.clan && data.clan.name) || "SIN CLAN",
      "stat-clan-level": data.clan && data.clan.level ? String(data.clan.level) : "\u2014",
      "stat-clan-meta": data.clan && data.clan.name
        ? `NIVEL ${data.clan.level || 0} ? ${data.clan.members || 0}/${data.clan.capacity || 0} MIEMBROS`
        : "SIN CLAN ASIGNADO",
      "stat-rank": rankLabel(data.rank, data.rankingPoints),
      "stat-rp": data.rankingPoints ? fmtInt(data.rankingPoints) : "\u2014",
      "stat-cs-rank": rankLabel(data.csRank, data.csRankingPoints),
      "stat-cs-rp": data.csRankingPoints ? fmtInt(data.csRankingPoints) : "\u2014",
      "stat-likes": data.liked ? fmtInt(data.liked) : "\u2014",
      "stat-kd": career.kd ? String(career.kd) : "\u2014",
      "stat-kd-2": career.kd ? String(career.kd) : "\u2014",
      "stat-matches": career.matches !== undefined ? fmtInt(career.matches) : "\u2014",
      "stat-wins": career.wins !== undefined ? fmtInt(career.wins) : "\u2014",
      "stat-kills": career.kills !== undefined ? fmtInt(career.kills) : "\u2014",
      "stat-dmg-match": matches
        ? (damage / matches).toLocaleString("es-ES", { minimumFractionDigits: 1, maximumFractionDigits: 1 })
        : "\u2014",
      "stat-topn": career.topN !== undefined ? fmtInt(career.topN) : "\u2014",
      "stat-winrate": matches ? `${((100 * (career.wins || 0)) / matches).toFixed(1)}% WR` : "\u2014",
      "stat-deaths": career.deaths !== undefined ? fmtInt(career.deaths) : "\u2014",
      "stat-headshot": career.headshotRate !== undefined ? `${career.headshotRate}%` : "\u2014",
      "stat-created": data.createdAt ? new Date(Number(data.createdAt) * 1000).toLocaleDateString("es-ES", { day: "2-digit", month: "2-digit", year: "numeric" }) : "\u2014",
      "stat-lastlogin": data.lastLoginAt ? new Date(Number(data.lastLoginAt) * 1000).toLocaleDateString("es-ES", { day: "2-digit", month: "2-digit", year: "numeric" }) : "\u2014",
      "stat-elite": data.hasElitePass ? "ELITE PASS ACTIVO" : "SIN ELITE PASS",
      "stat-prime": [data.primeLevel ? `PRIME ${data.primeLevel}` : "", new Date().toLocaleTimeString("es-ES", { hour: "2-digit", minute: "2-digit" })].filter(Boolean).join(" \u00b7 "),
      "stat-badges": data.badges ? fmtInt(data.badges) : "\u2014",
      "stat-signature": (data.signature || "").replace(/\[[^\]]*\]/g, "").trim() || "Sin firma.",
      "br-gauge-pct": `${brPct.toFixed(1)}%`,
      "cs-gauge-pct": `${csPct.toFixed(1)}%`,
      "br-gauge-points": `${fmtInt(brPts)} PTS`,
      "cs-gauge-points": `${fmtInt(csPts)} PTS`
    };

    Object.entries(map).forEach(([id, text]) => {
      const node = document.getElementById(id);
      if (node) node.textContent = text;
    });

    const brGauge = $("#br-gauge");
    if (brGauge) brGauge.style.setProperty("--pct", brPct.toFixed(1));
    const csGauge = $("#cs-gauge");
    if (csGauge) csGauge.style.setProperty("--pct", csPct.toFixed(1));

    setBar("br-rp-bar", brPct);
    setBar("cs-rp-bar", csPct);

    const kills = Number(career.kills) || 0;
    const wins = Number(career.wins) || 0;
    const deaths = Number(career.deaths) || 0;
    const topN = Number(career.topN) || 0;
    const kd = Number(career.kd) || 0;
    const hsRate = Number(career.headshotRate) || 0;
    const dpm = matches ? damage / matches : 0;
    const winRate = matches ? wins / matches : 0;
    const topRate = matches ? topN / matches : 0;
    const survival = matches ? Math.max(0, 1 - deaths / matches) : 0;
    const known = matches > 0;

    const effN = Math.min(1, winRate / 0.35);
    const lethalN = Math.min(1, kd / 4);
    const survN = Math.min(1, survival / 0.85);
    const accN = Math.min(1, hsRate / 60);
    const score = known
      ? Math.round(100 * (lethalN * 0.32 + effN * 0.28 + survN * 0.22 + accN * 0.18))
      : 0;

    const scoreNode = $("#combat-score");
    if (scoreNode) scoreNode.textContent = known ? String(score) : "\u2014";
    const combatRing = $("#combat-ring");
    if (combatRing) combatRing.style.strokeDashoffset = String(known ? 100 - score : 100);

    const syncNode = $("#stats-sync");
    if (syncNode) {
      const clock = new Date().toLocaleTimeString("es-ES", { hour: "2-digit", minute: "2-digit" });
      syncNode.textContent = `SINC ${clock}`;
    }

    const combatText = {
      "combat-eff": known ? `${(winRate * 100).toFixed(1)}%` : "\u2014",
      "combat-lethal": known && kd ? kd.toFixed(2) : "\u2014",
      "combat-surv": known ? `${(survival * 100).toFixed(0)}%` : "\u2014",
      "combat-acc": known && hsRate ? `${hsRate}%` : "\u2014",
      "radar-kd": known && kd ? kd.toFixed(2) : "\u2014",
      "radar-dmg": known && dpm ? Math.round(dpm).toLocaleString("es-ES") : "\u2014",
      "radar-wr": known ? `${(winRate * 100).toFixed(1)}%` : "\u2014",
      "radar-top": known ? `${(topRate * 100).toFixed(1)}%` : "\u2014",
      "radar-hs": known && hsRate ? `${hsRate}%` : "\u2014",
      "radar-lvl": level ? String(level) : "\u2014"
    };
    Object.entries(combatText).forEach(([id, text]) => {
      const node = document.getElementById(id);
      if (node) node.textContent = text;
    });

    setBar("combat-eff-bar", effN * 100);
    setBar("combat-lethal-bar", lethalN * 100);
    setBar("combat-surv-bar", survN * 100);
    setBar("combat-acc-bar", accN * 100);

    setBar("bar-dmg", Math.min(1, dpm / 1500) * 100);
    setBar("bar-kd", lethalN * 100);
    setBar("bar-matches", Math.min(1, matches / 2000) * 100);
    setBar("bar-wins", Math.min(1, wins / 400) * 100);
    setBar("bar-kills", Math.min(1, kills / 4000) * 100);
    setBar("bar-topn", Math.min(1, topN / 1500) * 100);
    setBar("bar-deaths", Math.min(1, deaths / 3000) * 100);
    setBar("bar-hs", accN * 100);

    buildCombatTicks();
    paintRadar([
      Math.min(1, kd / 4),
      Math.min(1, dpm / 1500),
      Math.min(1, winRate / 0.4),
      Math.min(1, topRate / 0.7),
      Math.min(1, hsRate / 60),
      Math.min(1, level / 80)
    ]);

    const avatar = $("#stats-avatar");
    if (avatar && data.uid && !LOCAL_MODE) {
      setImg("stats-avatar", apiUrl(`/api/banner?uid=${encodeURIComponent(data.uid)}&region=${encodeURIComponent(data.region || playerRegion)}`));
    }

    const brIcon = $("#br-rank-icon");
    if (brIcon) brIcon.src = `assets/ranks/${rankTier(data.rank)}.png`;
    const csIcon = $("#cs-rank-icon");
    if (csIcon) csIcon.src = `assets/ranks/${rankTier(data.csRank)}.png`;
    const brTile = brIcon && brIcon.closest(".rank-tile");
    if (brTile) brTile.dataset.tier = rankTier(data.rank);
    const csTile = csIcon && csIcon.closest(".rank-tile");
    if (csTile) csTile.dataset.tier = rankTier(data.csRank);

    const bar = $("#level-bar");
    if (bar) bar.style.setProperty("--fill", `${Math.min(100, (level / 80) * 100)}%`);
  }

  async function loadPlayer(options = {}) {
    if (LOCAL_MODE) {
      const cached = readPlayer();
      if (cached) renderPlayer(cached);
      if (options.toast) toast("Modo local · datos guardados.");
      return;
    }
    if (playerBusy) return playerBusy;
    playerBusy = (async () => {
      const controller = new AbortController();
      const timeout = window.setTimeout(() => controller.abort(), 16000);
      try {
        const url = apiUrl(`/api/player?uid=${encodeURIComponent(playerUid)}&region=${encodeURIComponent(playerRegion)}`);
        const response = await fetch(url, { signal: controller.signal, headers: { Accept: "application/json" } });
        if (!response.ok) throw new Error(`HTTP ${response.status}`);
        const raw = await response.json();
        if (!raw || !raw.ok) throw new Error("jugador no encontrado");
        const previous = readPlayer();
        const data = {
          ...raw,
          career: raw.career || (previous && previous.career) || null,
          rankingPoints: raw.rankingPoints || (previous && previous.rankingPoints) || 0,
          liked: raw.liked || (previous && previous.liked) || 0
        };
        renderPlayer(data);
        if (options.toast) toast(`Jugador cargado · ${data.name}`);
      } catch (error) {
        logEvent("feed", `Jugador: ${error.message || "sin respuesta"}`);
        const cached = readPlayer();
        if (cached) renderPlayer(cached);
        const sheet = $("#player-sheet");
        if (sheet) sheet.classList.remove("is-loading");
        if (options.toast) toast("No se pudo consultar la API. Datos en caché.");
      } finally {
        window.clearTimeout(timeout);
        playerBusy = false;
      }
    })();
    return playerBusy;
  }

  function bindPlayer() {
    const cached = readPlayer();
    if (cached) {
      playerUid = cached.uid || playerUid;
      playerRegion = cached.region || playerRegion;
      renderPlayer(cached);
      if (Date.now() - (cached.cachedAt || 0) < PLAYER_TTL) return;
    } else {
      const sheet = $("#player-sheet");
      if (sheet) sheet.classList.add("is-loading");
    }
    loadPlayer();
  }

  function bindPlayerControls() {
    const copy = $("#player-copy");
    if (copy) {
      copy.addEventListener("click", async () => {
        const value = $("#player-uid");
        if (!value) return;
        try {
          await navigator.clipboard.writeText(value.textContent.trim());
          toast("UID copiado.");
        } catch (error) {
          toast("No se pudo copiar el UID.");
        }
      });
    }

    const change = $("#player-change");
    const form = $("#player-form");
    if (change && form) {
      change.addEventListener("click", () => {
        form.hidden = !form.hidden;
        if (!form.hidden) {
          const input = $("#player-uid-input");
          if (input) {
            input.value = playerUid;
            input.focus();
          }
        }
      });
    }

    const search = $("#player-search");    if (search) {
      search.addEventListener("click", () => {
        const input = $("#player-uid-input");
        const region = $("#player-region-input");
        const uid = input ? input.value.replace(/\D/g, "") : "";
        if (!/^\d{6,12}$/.test(uid)) {
          toast("UID inválido. Debe tener 6 a 12 dígitos.");
          if (input) input.focus();
          return;
        }
        playerUid = uid;
        playerRegion = region && region.value ? region.value : playerRegion;
        if (form) form.hidden = true;
        const sheet = $("#player-sheet");
        if (sheet) sheet.classList.add("is-loading");
        loadPlayer({ toast: true });
      });
    }

    const refresh = $("#stats-refresh");
    if (refresh) {
      refresh.addEventListener("click", async () => {
        if (refresh.classList.contains("is-spinning")) return;
        refresh.classList.add("is-spinning");
        await loadPlayer({ toast: true });
        refresh.classList.remove("is-spinning");
      });
    }

    const input = $("#player-uid-input");
    if (input) {
      input.addEventListener("keydown", (event) => {
        if (event.key !== "Enter") return;
        event.preventDefault();
        if (search) search.click();
      });
    }
  }

  /* ── model viewer ──────────────────────────────────────── */

  /* ── ajustes ──────────────────────────────────────────── */

  function syncSettingsPlayer(data) {
    const player = data || {};
    const uidInput = $("#settings-uid");
    if (uidInput && document.activeElement !== uidInput) {
      uidInput.value = player.uid || playerUid || "";
    }
    const regionInput = $("#settings-region");
    if (regionInput && document.activeElement !== regionInput) {
      regionInput.value = player.region || playerRegion || "BD";
    }
    const state = $("#settings-player-state");
    if (state) {
      state.textContent = player.uid ? `UID ${player.uid}` : "SIN DATOS";
    }
    renderLicense();
  }

  function armConfirm(button, message, run) {
    if (!button) return;
    if (button.dataset.armed === "1") {
      button.dataset.armed = "";
      const target = button.querySelector("strong") || button;
      target.textContent = button.dataset.prevText || target.textContent;
      delete button.dataset.prevText;
      run();
      return;
    }
    const target = button.querySelector("strong") || button;
    const previous = target.textContent;
    button.dataset.armed = "1";
    button.dataset.prevText = previous;
    target.textContent = message;
    window.setTimeout(() => {
      if (button.dataset.armed !== "1") return;
      button.dataset.armed = "";
      target.textContent = previous;
      delete button.dataset.prevText;
    }, 3200);
  }

  function bindSettings() {
    applyPrefs();
    syncSettingsPlayer(readPlayer() || { uid: playerUid, region: playerRegion });

    $$(".switch[data-setting]").forEach((button) => {
      button.addEventListener("click", () => {
        const name = button.dataset.setting;
        if (!(name in prefs)) return;
        prefs[name] = !prefs[name];
        button.setAttribute("aria-checked", String(prefs[name]));
        savePrefs();
        applyPrefs();

        if (name === "motion") {
          if (backgroundApi) backgroundApi.setMotion(prefs.motion);
          toast(prefs.motion ? "Fondo animado activado." : "Fondo animado en pausa.");
        }
        if (name === "haptics" && prefs.haptics) haptic();
        if (name === "contrast") {
          toast(prefs.contrast ? "Alto contraste activado." : "Contraste normal.");
        }
      });
    });

    const form = $("#settings-player");
    if (form) {
      form.addEventListener("submit", (event) => {
        event.preventDefault();
        const uidInput = $("#settings-uid");
        const uid = (uidInput ? uidInput.value : "").replace(/\D/g, "");
        if (!/^\d{6,12}$/.test(uid)) {
          toast("UID inválido. Debe tener 6 a 12 dígitos.");
          if (uidInput) uidInput.focus();
          return;
        }
        const region = $("#settings-region");
        playerUid = uid;
        playerRegion = region && region.value ? region.value : playerRegion;
        try {
          localStorage.removeItem(PLAYER_STORE);
        } catch (error) {
          /* storage is optional */
        }
        const state = $("#settings-player-state");
        if (state) state.textContent = "CARGANDO";
        syncSettingsPlayer({ uid: playerUid, region: playerRegion });
        loadPlayer({ toast: true });
        show("stats");
      });
    }

    const clearPlayer = $("#settings-clear-player");
    if (clearPlayer) {
      clearPlayer.addEventListener("click", () => {
        try {
          localStorage.removeItem(PLAYER_STORE);
        } catch (error) {
          /* storage is optional */
        }
        loadPlayer();
        renderLicense();
        toast("Caché del jugador vaciada.");
      });
    }

    const reset = $("#settings-reset");
    if (reset) {
      reset.addEventListener("click", () => {
        armConfirm(reset, "¿Seguro? Toca otra vez", () => {
          const key = readKey() || activeKey;
          if (key) postLicense("release", key);
          try {
            localStorage.clear();
            sessionStorage.clear();
          } catch (error) {
            /* storage is optional */
          }
          location.replace(location.pathname);
        });
      });
    }

    const copyKey = $("#settings-key");
    if (copyKey) {
      copyKey.addEventListener("click", async () => {
        if (!activeKey) {
          toast("No hay key activa.");
          return;
        }
        try {
          await navigator.clipboard.writeText(activeKey);
          toast("Key copiada.");
        } catch (error) {
          toast("No se pudo copiar la key.");
        }
      });
    }

    const release = $("#license-release");
    if (release) {
      release.addEventListener("click", () => {
        armConfirm(release, "¿Liberar?", async () => {
          const key = readKey() || activeKey;
          const state = key ? await postLicense("release", key) : null;
          license = state && state.online ? state : { status: "unbound", online: false };
          clearKey();
          show("activate");
          toast(state && state.ok ? "Key liberada de este dispositivo." : "Key liberada localmente.");
        });
      });
    }

    const renew = $("#license-renew");
    if (renew) {
      renew.addEventListener("click", async () => {
        const key = readKey() || activeKey;
        if (!key) {
          toast("No hay key que renovar.");
          return;
        }
        if (renew.disabled) return;
        renew.disabled = true;
        const state = await postLicense("renew", key);
        renew.disabled = false;
        license = state;
        renderLicense();
        if (state.online && state.ok) toast(`Key renovada hasta ${fmtDate(state.expires)}.`);
        else toast(state.detail || "No se pudo renovar la key.");
      });
    }

    const change = $("#license-change");
    if (change) {
      change.addEventListener("click", async () => {
        const key = readKey() || activeKey;
        if (key) postLicense("release", key);
        license = { status: "unbound", online: license.online !== false };
        clearKey();
        show("activate");
        const input = $("#key-input");
        if (input) {
          input.value = "";
          input.focus();
        }
        toast("Introduce la nueva key.");
      });
    }
  }

  function armViewer() {
    const viewer = $("#bunny-viewer");
    const loading = $("#viewer-loading");
    if (!viewer || !loading) return;

    if (viewer.loaded) loading.hidden = true;

    if (!window.customElements || !window.customElements.get("model-viewer")) {
      window.setTimeout(() => {
        const label = loading.querySelector("span:last-child");
        if (!window.customElements.get("model-viewer") && label) {
          label.textContent = "Vista previa no disponible";
        }
      }, 1600);
    }
  }

  function bindViewer() {
    const viewer = $("#bunny-viewer");
    const loading = $("#viewer-loading");
    if (!viewer || !loading) return;

    viewer.addEventListener("load", () => {
      loading.hidden = true;
    });

    viewer.addEventListener("error", () => {
      const label = loading.querySelector("span:last-child");
      if (label) label.textContent = "No se pudo cargar el modelo";
    });

    let dragging = false;
    let lastFrame = performance.now();
    const hero = viewer.closest(".home-hero");
    const engage = (on) => {
      dragging = on;
      if (hero) hero.classList.toggle("is-turning", on);
    };
    viewer.addEventListener("pointerdown", () => { engage(true); });
    window.addEventListener("pointerup", () => { engage(false); });
    window.addEventListener("pointercancel", () => { engage(false); });

    const spin = (now) => {
      const delta = Math.min(0.06, (now - lastFrame) / 1000);
      lastFrame = now;
      if (autoRotate && !dragging && viewer.loaded) {
        const orbit = viewer.getCameraOrbit();
        const theta = (orbit.theta - 0.16 * delta) * (180 / Math.PI);
        const phi = orbit.phi * (180 / Math.PI);
        viewer.setAttribute("camera-orbit", `${theta.toFixed(2)}deg ${phi.toFixed(2)}deg ${orbit.radius.toFixed(2)}m`);
        if (typeof viewer.jumpCameraToGoal === "function") viewer.jumpCameraToGoal();
      }
      requestAnimationFrame(spin);
    };
    requestAnimationFrame(spin);

    window.setTimeout(() => {
      if (viewer.loaded) loading.hidden = true;
    }, 5200);

    const rotate = $("#viewer-rotate");
    if (rotate) {
      rotate.addEventListener("click", () => {
        autoRotate = !autoRotate;
        if (autoRotate) viewer.setAttribute("auto-rotate", "");
        else viewer.removeAttribute("auto-rotate");
        rotate.setAttribute("aria-pressed", String(autoRotate));
      });
    }

    const reset = $("#viewer-reset");
    if (reset) {
      reset.addEventListener("click", () => {
        viewer.setAttribute("camera-orbit", "0deg 84deg 3.2m");
        viewer.setAttribute("camera-target", "0m 0.5m 0m");
        viewer.setAttribute("field-of-view", "31deg");
        if (typeof viewer.jumpCameraToGoal === "function") viewer.jumpCameraToGoal();
        toast("Vista restablecida.");
      });
    }

    $$("[data-target]").forEach((button) => {
      button.addEventListener("click", () => {
        const target = button.dataset.target;
        const copy = {
          head: "Cabeza · máscara y visor.",
          neck: "Cuello · capucha técnica.",
          chest: "Pecho · placas de crisol."
        }[target];
        if (copy) toast(copy);
        $$(".hotspot").forEach((item) => item.classList.toggle("is-active", item === button));
      });
    });

    const favorite = $("#favorite");
    if (favorite) {
      favorite.addEventListener("click", () => {
        const next = favorite.getAttribute("aria-pressed") !== "true";
        favorite.setAttribute("aria-pressed", String(next));
        toast(next ? "Bunny Bundle en favoritos." : "Quitado de favoritos.");
      });
    }

    const equip = $("#equip-btn");
    if (equip) {
      equip.addEventListener("click", () => {
        equip.classList.add("is-done");
        const label = equip.querySelector("span");
        if (label) label.textContent = "Bundle equipado";
        toast("Bunny Bundle equipado en tu cuenta.");
      });
    }

    const comment = $("#comment-input");
    const send = $("#comment-send");
    const addComment = () => {
      if (!comment) return;
      const text = comment.value.trim();
      if (!text) {
        comment.focus();
        return;
      }
      comment.value = "";
      toast("Comentario añadido al drop.");
    };

    if (send) send.addEventListener("click", addComment);
    if (comment) {
      comment.addEventListener("keydown", (event) => {
        if (event.key === "Enter") {
          event.preventDefault();
          addComment();
        }
      });
    }
  }

  /* ── boot ──────────────────────────────────────────────── */

  function boot() {
    deviceId = ensureDeviceId();
    prefs = readPrefs();
    applyPrefs();
    if (backgroundApi) backgroundApi.setMotion(prefs.motion);

    updateClock();
    updateGreeting();
    window.setInterval(updateClock, 20000);

    bindViewer();
    bindPlayer();
    bindPlayerControls();
    bindSettings();
    bindLogs();
    renderLogs();

    const params = new URLSearchParams(location.search);
    const preview = params.get("screen");
    const stored = readKey();

    if (preview) {
      if (preview === "activate") {
        activated = false;
        document.documentElement.dataset.activated = "false";
        show("activate", { silent: true });
        return;
      }
      // Preview jumps still respect consent: no key, no shell.
      if (!termsAccepted()) {
        show("activate", { silent: true });
        return;
      }
      const key = stored && KEY_RE.test(normalizeKey(stored)) ? normalizeKey(stored) : DEMO_KEY;
      applyKey(key);
      show(preview, { silent: true });
      refreshLicense(key);
      return;
    }

    if (stored) {
      const key = normalizeKey(stored);
      applyKey(KEY_RE.test(key) ? key : DEMO_KEY);
      if (KEY_RE.test(key)) writeKey(key);
      show((location.hash || "").replace("#", "") || "home", { silent: true });
      refreshLicense(key).then((state) => {
        if (state.ok) return;
        const message =
          state.status === "device_mismatch"
            ? "Key activa en otro dispositivo. Libérala desde ese equipo."
            : state.status === "expired"
              ? "Esta key caducó. Pide una nueva."
              : state.status === "offline"
                ? "Sin conexión. No se pudo verificar tu key."
                : "Key no reconocida.";
        clearKey();
        show("activate", { silent: true });
        showKeyError(message);
      });
      return;
    }

    show("activate", { silent: true });
  }

  /* ── events ────────────────────────────────────────────── */

  document.addEventListener(
    "pointerdown",
    (event) => {
      if (!prefs.haptics) return;
      if (event.pointerType === "mouse" && event.button !== 0) return;
      const target = event.target.closest("button, [role='button'], .link-row, .store-item, .pack, .lesson");
      if (!target) return;
      if (target.hasAttribute("disabled")) return;
      haptic();
    },
    { passive: true }
  );

  document.addEventListener("click", (event) => {
    const nav = event.target.closest("[data-nav]");
    if (nav) {
      event.preventDefault();
      show(nav.dataset.nav);
      return;
    }

    const toastTarget = event.target.closest("[data-toast]");
    if (toastTarget) {
      if (toastTarget.tagName === "A") event.preventDefault();
      toast(toastTarget.dataset.toast);
    }
  });

  document.addEventListener("keydown", (event) => {
    if ((event.metaKey || event.ctrlKey) && event.key.toLowerCase() === "k") {
      event.preventDefault();
      paletteOpen ? closePalette() : openPalette();
      return;
    }

    if ((event.metaKey || event.ctrlKey) && event.shiftKey && event.key.toLowerCase() === "a") {
      event.preventDefault();
      openSheet("key-sheet");
      return;
    }

    if (event.key === "Escape") {
      if (paletteOpen) {
        closePalette();
        return;
      }
      closeSheets();
    }
  });

  scrim.addEventListener("click", closeSheets);

  $$("[data-close-sheet]").forEach((button) => {
    button.addEventListener("click", closeSheets);
  });

  const keyChip = $("#key-chip");
  if (keyChip) keyChip.addEventListener("click", () => openSheet("key-sheet"));

  const keyOrb = $("#key-orb");
  if (keyOrb) keyOrb.addEventListener("click", () => openSheet("key-sheet"));

  const paletteOpenButton = $("#palette-open");
  if (paletteOpenButton) paletteOpenButton.addEventListener("click", openPalette);

  const homePalette = $("#home-palette");
  if (homePalette) homePalette.addEventListener("click", openPalette);

  const palette = $("#palette");
  if (palette) {
    palette.addEventListener("click", (event) => {
      if (event.target === palette) closePalette();
      const item = event.target.closest("li[data-index]");
      if (item) runCommand(paletteResults[Number(item.dataset.index)]);
    });
  }

  const paletteInput = $("#palette-input");
  if (paletteInput) {
    paletteInput.addEventListener("input", () => {
      paletteIndex = 0;
      renderPalette(paletteInput.value);
    });

    paletteInput.addEventListener("keydown", (event) => {
      if (event.key === "ArrowDown") {
        event.preventDefault();
        paletteIndex = Math.min(paletteResults.length - 1, paletteIndex + 1);
        renderPalette(paletteInput.value);
      }
      if (event.key === "ArrowUp") {
        event.preventDefault();
        paletteIndex = Math.max(0, paletteIndex - 1);
        renderPalette(paletteInput.value);
      }
      if (event.key === "Enter") {
        event.preventDefault();
        runCommand(paletteResults[paletteIndex]);
      }
    });
  }

  const form = $("#activate-form");
  const keyInput = $("#key-input");

  /* terms gate --------------------------------------------------------
     Nothing touches the key field until the terms are accepted. The
     acceptance is versioned, so editing terms.json re-asks every device. */
  const termsGate = $("#terms-gate");
  const termsCheck = $("#terms-check");
  const TERMS_VERSION = termsGate?.dataset.termsVersion || "";
  const keyField = $("#key-field");
  const activateCard = document.querySelector(".activate__card");

  function applyTermsGate(accepted) {
    [
      keyInput,
      $("#key-paste"),
      $("#udid-input"),
      $("#udid-paste"),
      $("#udid-self"),
      $("#activate-btn"),
      $("#demo-key"),
      $("#shortcut-open"),
    ].forEach((node) => {
      if (node) node.disabled = !accepted;
    });
    keyField?.classList.toggle("is-locked", !accepted);
    activateCard?.classList.toggle("is-unlocked", accepted);
    if (termsCheck) termsCheck.checked = accepted;
    if (termsGate) termsGate.dataset.accepted = accepted ? "true" : "false";
    const hint = $("#terms-hint");
    if (hint) {
      hint.textContent = accepted
        ? "Términos aceptados. Ya puedes pegar o escribir tu key."
        : hint.dataset.locked || hint.textContent;
    }
  }

  function acceptTerms(accepted) {
    try {
      if (accepted) localStorage.setItem(TERMS_STORE, TERMS_VERSION);
      else localStorage.removeItem(TERMS_STORE);
    } catch (error) {
      /* private mode: the gate still holds for this session */
    }
    applyTermsGate(accepted);
    if (accepted) {
      keyInput?.focus();
      toast("Términos aceptados.");
    }
  }

  const termsHint = $("#terms-hint");
  if (termsHint) termsHint.dataset.locked = termsHint.textContent;

  if (termsCheck) {
    termsCheck.addEventListener("change", () => acceptTerms(termsCheck.checked));
  }

  applyTermsGate(termsAccepted());

  const udidInput = $("#udid-input");
  if (udidInput) {
    udidInput.value = ensureUDID();
    udidInput.addEventListener("input", () => {
      const clean = udidInput.value.toUpperCase().replace(/[^A-Z0-9-]/g, "").slice(0, 64);
      if (clean !== udidInput.value) udidInput.value = clean;
      clearKeyError();
    });
  }

  const udidPaste = $("#udid-paste");
  if (udidPaste && udidInput) {
    udidPaste.addEventListener("click", async () => {
      if (termsBlocked()) return;
      try {
        const text = await navigator.clipboard.readText();
        if (text) {
          udidInput.value = text.toUpperCase().replace(/[^A-Z0-9-]/g, "").slice(0, 64);
          clearKeyError();
          toast("UDID pegado.");
        }
      } catch (error) {
        udidInput.focus();
        toast("Mant?n pulsado el campo para pegar.");
      }
    });
  }

  const udidSelf = $("#udid-self");
  if (udidSelf && udidInput) {
    udidSelf.addEventListener("click", () => {
      if (termsBlocked()) return;
      udidInput.value = ensureUDID();
      clearKeyError();
      toast("UDID de este navegador.");
    });
  }

  if (keyInput) {
    keyInput.addEventListener("paste", (event) => {
      if (!termsAccepted()) {
        event.preventDefault();
        termsBlocked();
      }
    });
  }

  if (keyInput) {
    keyInput.addEventListener("input", () => {
      const formatted = formatTyping(keyInput.value);
      if (formatted !== keyInput.value) {
        keyInput.value = formatted;
        keyInput.setSelectionRange(formatted.length, formatted.length);
      }
      clearKeyError();
    });
  }

  const paste = $("#key-paste");
  if (paste) {
    paste.addEventListener("click", async () => {
      if (termsBlocked()) return;
      try {
        const text = await navigator.clipboard.readText();
        if (keyInput && text) {
          keyInput.value = formatTyping(text);
          clearKeyError();
          keyInput.focus();
          toast("Key pegada.");
        }
      } catch (error) {
        if (keyInput) keyInput.focus();
        toast("Mantén pulsado el campo para pegar.");
      }
    });
  }

  if (form && keyInput) {
    form.addEventListener("submit", (event) => {
      event.preventDefault();
      if (termsBlocked()) return;
      const key = normalizeKey(keyInput.value);

      if (!KEY_RE.test(key)) {
        showKeyError("La key no tiene el formato correcto.");
        keyInput.focus();
        return;
      }

      const udid = udidInput ? udidInput.value.trim().toUpperCase() : ensureUDID();
      if (!/^[A-Z0-9-]{8,64}$/.test(udid)) {
        showKeyError("El UDID no es v?lido: 8 a 64 caracteres alfanum?ricos.");
        udidInput?.focus();
        return;
      }
      writeUDID(udid);

      clearKeyError();
      submitKey(key);
    });
  }

  const demo = $("#demo-key");
  if (demo && keyInput) {
    demo.addEventListener("click", () => {
      if (termsBlocked()) return;
      keyInput.value = DEMO_KEY;
      clearKeyError();
      keyInput.focus();
      toast("Key de demostración lista.");
    });
  }

  const shortcutOpen = $("#shortcut-open");
  if (shortcutOpen) {
    shortcutOpen.addEventListener("click", () => {
      if (termsBlocked()) return;
      openSheet("shortcut-sheet");
    });
  }

  const shortcutDone = $("#shortcut-done");
  if (shortcutDone) {
    shortcutDone.addEventListener("click", () => {
      const stored = readKey();
      if (stored) {
        const key = normalizeKey(stored);
        if (KEY_RE.test(key)) {
          applyKey(key);
          closeSheets();
          show("home");
          toast("Key recibida desde Atajos.");
          return;
        }
      }
      toast("Aún no detecto la key. Ejecuta el atajo y vuelve.");
    });
  }

  const shortcutRun = $("#shortcut-run");
  if (shortcutRun) {
    shortcutRun.addEventListener("click", (event) => {
      const isDesktop = !/iPhone|iPad|iPod/i.test(navigator.userAgent);
      if (isDesktop) {
        event.preventDefault();
        toast("Abre Atajos en tu iPhone para ejecutar el atajo.");
      }
    });
  }

  /* ── registro · Ajustes ───────────────────────────────── */

  const LOG_STORE = "apple-store-logs";
  const LOG_LIMIT = 120;

  function readLogs() {
    try {
      const raw = localStorage.getItem(LOG_STORE);
      const data = raw ? JSON.parse(raw) : [];
      return Array.isArray(data) ? data.filter((item) => item && item.message) : [];
    } catch (error) {
      return [];
    }
  }

  function writeLogs(list) {
    try {
      localStorage.setItem(LOG_STORE, JSON.stringify(list.slice(0, LOG_LIMIT)));
    } catch (error) {
      /* private mode: the entry still lives for this session */
    }
  }

  function logEvent(channel, message) {
    if (!message) return;
    const list = readLogs();
    const kind = String(channel || "app").toLowerCase();
    const text = String(message).slice(0, 240);
    const last = list[0];
    if (last && last.channel === kind && last.message === text && Date.now() - last.at < 60_000) {
      return;
    }
    list.unshift({ at: Date.now(), channel: kind, message: text });
    writeLogs(list);
  }

  function fmtLogTime(stamp) {
    try {
      return new Date(stamp).toLocaleTimeString("es-ES", { hour12: false });
    } catch (error) {
      return "--:--";
    }
  }

  function renderLogs() {
    const host = $("#logs-list");
    if (!host) return;
    const list = readLogs();
    const count = $("#logs-count");
    if (count) count.textContent = `${list.length} EVENTO${list.length === 1 ? "" : "S"}`;
    host.textContent = "";
    list.slice(0, 6).forEach((entry) => {
      const row = document.createElement("li");
      row.className = "logs-row";
      const channel = document.createElement("span");
      channel.className = "logs-row__ch";
      channel.textContent = entry.channel;
      const body = document.createElement("span");
      body.className = "logs-row__msg";
      const time = document.createElement("time");
      time.dateTime = new Date(entry.at).toISOString();
      time.textContent = fmtLogTime(entry.at);
      body.append(time, document.createTextNode(entry.message));
      row.append(channel, body);
      host.append(row);
    });
    const empty = $("#logs-empty");
    if (empty) empty.hidden = list.length > 0;
  }

  function bindLogs() {
    const copy = $("#logs-copy");
    if (copy) {
      copy.addEventListener("click", async () => {
        const list = readLogs();
        if (!list.length) {
          toast("Sin eventos.");
          return;
        }
        const text = list
          .map((entry) => `${new Date(entry.at).toISOString()} [${entry.channel}] ${entry.message}`)
          .join("\n");
        try {
          await navigator.clipboard.writeText(text);
          toast("Registro copiado.");
        } catch (error) {
          toast("No se pudo copiar.");
        }
      });
    }
    const clear = $("#logs-clear");
    if (clear) {
      clear.addEventListener("click", () => {
        try {
          localStorage.removeItem(LOG_STORE);
        } catch (error) {
          /* nothing to clear */
        }
        renderLogs();
        toast("Registro limpio.");
      });
    }
  }

  /* ── parches · activación desde Inicio ────────────────── */

  const PATCH_STORE = "apple-store-patches";
  const PATCH_STATE = { head: "CABEZA", neck: "CUELLO", drag: "DRAG", pecho: "PECHO", "holo-blue": "HOLO BLUE" };
  let patchCatalog = null;

  function readPatches() {
    try {
      const raw = localStorage.getItem(PATCH_STORE);
      const data = raw ? JSON.parse(raw) : {};
      return data && typeof data === "object" ? data : {};
    } catch (error) {
      return {};
    }
  }

  function writePatch(id) {
    const data = readPatches();
    const now = Date.now();
    data[id] = now;
    data.last = id;
    try {
      localStorage.setItem(PATCH_STORE, JSON.stringify(data));
    } catch (error) {
      /* private mode: the tile still shows ready for this session */
    }
    return data;
  }

  function patchPill(id) {
    return document.querySelector(`.patch-pill[data-patch-activate="${id}"]`);
  }

  function paintPatches() {
    const data = readPatches();
    const last = data.last;
    Object.keys(PATCH_STATE).forEach((id) => {
      const pill = patchPill(id);
      if (!pill) return;
      pill.classList.toggle("is-ready", Boolean(data[id]));
      pill.classList.toggle("is-armed", Boolean(data[id]) && id === last);
    });
    const badge = $("#holo-badge");
    if (badge) {
      badge.innerHTML = data["holo-blue"] ? "ACTIVADO<br>EN EL JUEGO" : "LISTO PARA<br>ACTIVAR";
    }
  }

  async function loadPatchCatalog() {
    const sources = ["patches/aim/catalog.json", "patches/holo/catalog.json"];
    const merged = new Map();
    for (const source of sources) {
      try {
        const res = await fetch(source, { cache: "no-store" });
        if (!res.ok) continue;
        const data = await res.json();
        if (!Array.isArray(data?.patches)) continue;
        data.patches.forEach((patch) => {
          if (patch && patch.id) merged.set(patch.id, patch);
        });
      } catch (error) {
        logEvent("patch", `Catálogo ${source}: ${error.message || "sin respuesta"}`);
      }
    }
    if (merged.size) patchCatalog = merged;
  }

  function downloadPatch(patch, id) {
    const file = patch?.file || `${id}.NEXIUM`;
    const href = patch?.download || `patches/aim/${file}`;
    const link = document.createElement("a");
    link.href = href;
    link.download = file;
    link.rel = "noopener";
    document.body.append(link);
    link.click();
    link.remove();
  }

  function openPatchSheet(id) {
    const patch = patchCatalog?.get(id);
    const name = patch?.name || PATCH_STATE[id] || id.toUpperCase();
    const file = patch?.file || `${id}.NEXIUM`;
    const hash = patch?.sha256 || "";

    const setName = $("#patch-sheet-name");
    const setFile = $("#patch-sheet-file");
    const setFile2 = $("#patch-sheet-file-2");
    const setHash = $("#patch-sheet-hash");
    const setState = $("#patch-sheet-state");

    if (setName) setName.textContent = name;
    if (setFile) setFile.textContent = file;
    if (setFile2) setFile2.textContent = file;
    if (setHash) setHash.textContent = hash ? `${hash.slice(0, 16)}…` : "hash del catálogo en línea";
    if (setState) setState.textContent = "LISTO";

    const again = $("#patch-sheet-again");
    if (again) {
      again.onclick = () => {
        downloadPatch(patchCatalog?.get(id), id);
        toast("Descargando de nuevo.");
      };
    }

    openSheet("patch-sheet");
  }

  function activatePatch(id) {
    if (!PATCH_STATE[id]) return;
    if (!activated) {
      toast("Activa tu key para usar parches.");
      show("activate");
      return;
    }
    if (["invalid", "expired", "device_mismatch"].includes(license.status)) {
      toast("La key no está activa en este dispositivo.");
      return;
    }

    const pill = patchPill(id);
    if (pill?.classList.contains("is-busy")) return;
    pill?.classList.add("is-busy");
    downloadPatch(patchCatalog?.get(id), id);
    writePatch(id);
    paintPatches();
    window.setTimeout(() => pill?.classList.remove("is-busy"), 700);
    logEvent("patch", `${PATCH_STATE[id]} listo · ${(patchCatalog?.get(id)?.file) || `${id}.NEXIUM`}`);
    openPatchSheet(id);
    haptic();
  }

  function focusPatches() {
    const hud = $("#patch-hud");
    const hero = $(".home-hero");
    if (hud) {
      hud.classList.remove("is-pulsing");
      void hud.offsetWidth;
      hud.classList.add("is-pulsing");
      window.setTimeout(() => hud.classList.remove("is-pulsing"), 2000);
    }
    hero?.scrollIntoView({ behavior: "smooth", block: "center" });
    if (!activated) {
      toast("Activa tu key para usar parches.");
      show("activate");
    }
  }

  function openPatchShortcut(id) {
    const isIOS = /iPad|iPhone|iPod/.test(navigator.userAgent)
      || (navigator.platform === "MacIntel" && navigator.maxTouchPoints > 1);
    const deepLink = `nexium://patch/${encodeURIComponent(id)}`;
    if (!isIOS) {
      navigator.clipboard?.writeText(deepLink);
      toast("Enlace nexium:// copiado. Ábrelo en Atajos.");
      return;
    }
    // A one-time Shortcut named NEXIUM receives the id and opens the app.
    const shortcut = `shortcuts://run-shortcut?name=NEXIUM&input=text&text=${encodeURIComponent(id)}`;
    window.location.href = shortcut;
    logEvent("patch", `Atajos · ${id}`);
  }

  document.addEventListener("click", (event) => {
    const activator = event.target.closest("[data-patch-activate]");
    if (activator) {
      event.preventDefault();
      activatePatch(activator.dataset.patchActivate);
      return;
    }
    const sheet = event.target.closest("[data-patch-sheet]");
    if (sheet) {
      event.preventDefault();
      openPatchSheet(sheet.dataset.patchSheet);
      return;
    }
    const shortcut = event.target.closest("[data-patch-shortcut]");
    if (shortcut) {
      event.preventDefault();
      openPatchShortcut(shortcut.dataset.patchShortcut);
      return;
    }
    const focus = event.target.closest("[data-patch-focus]");
    if (focus) {
      focusPatches();
    }
  });

  loadPatchCatalog().then(paintPatches);
  paintPatches();

  document.addEventListener("visibilitychange", () => {
    if (!document.hidden) resumeFromShortcut();
  });
  window.addEventListener("focus", resumeFromShortcut);

  const keyCopy = $("#key-copy");
  if (keyCopy) {
    keyCopy.addEventListener("click", async () => {
      const value = $("#key-display-value");
      if (!value) return;
      try {
        await navigator.clipboard.writeText(value.textContent);
        toast("Key copiada.");
      } catch (error) {
        toast("No se pudo copiar la key.");
      }
    });
  }

  const keyRefresh = $("#key-refresh");
  if (keyRefresh) {
    keyRefresh.addEventListener("click", async () => {
      const key = readKey() || activeKey;
      if (!key) {
        toast("No hay key que renovar.");
        return;
      }
      if (keyRefresh.disabled) return;
      keyRefresh.disabled = true;
      const state = await postLicense("renew", key);
      keyRefresh.disabled = false;
      license = state;
      renderLicense();
      if (state.online && state.ok) toast(`Key renovada hasta ${fmtDate(state.expires)}.`);
      else toast(state.detail || "No se pudo renovar la key.");
    });
  }

  const keyDeactivate = $("#key-deactivate");
  if (keyDeactivate) keyDeactivate.addEventListener("click", deactivateKey);

  $$("[data-range]").forEach((button) => {
    button.addEventListener("click", () => {
      currentRange = Number(button.dataset.range) || 14;
      $$("[data-range]").forEach((item) =>
        item.setAttribute("aria-pressed", String(item === button))
      );
      renderBars(currentRange);
    });
  });

  $$(".chip[data-filter]").forEach((button) => {
    button.addEventListener("click", () => {
      const filter = button.dataset.filter;
      $$(".chip[data-filter]").forEach((item) =>
        item.setAttribute("aria-pressed", String(item === button))
      );
      $$(".pack").forEach((pack) => {
        pack.classList.toggle("is-hidden", filter !== "all" && pack.dataset.tier !== filter);
      });
    });
  });

  $$('[data-patch-download]').forEach((button) => {
    button.addEventListener("click", () => {
      if (!activated) {
        toast("Activa una key para descargar parches.");
        show("activate");
        return;
      }

      const path = button.dataset.patchDownload;
      if (!path) return;

      const download = document.createElement("a");
      download.href = path;
      download.download = button.dataset.filename || path.split("/").pop().replace(/\.TRYSTORE$/i, ".NEXIUM") || "patch.NEXIUM";
      download.hidden = true;
      document.body.appendChild(download);
      download.click();
      download.remove();
      toast("Paquete Nexium listo para importar.");
    });
  });

  document.addEventListener("keydown", (event) => {
    if (event.key !== "Enter" && event.key !== " ") return;
    const target = event.target.closest("[data-nav][role='button']");
    if (!target) return;
    event.preventDefault();
    show(target.dataset.nav);
  });

  /* ── background ────────────────────────────────────────── */

  function initBackground() {
    const canvas = $("#bg-plexus");
    const video = $("#bg-video");
    if (!canvas || !video) return;

    const ctx = canvas.getContext("2d");
    if (!ctx) return;

    const reduce = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    let width = 0;
    let height = 0;
    let nodes = [];
    let raf = 0;
    let last = 0;
    let running = false;
    let motion = !reduce;

    const seed = (count) =>
      Array.from({ length: count }, () => ({
        x: Math.random(),
        y: Math.random(),
        vx: (Math.random() - 0.5) * 0.00004,
        vy: (Math.random() - 0.5) * 0.00004,
        r: 0.6 + Math.random() * 1.3,
        a: 0.22 + Math.random() * 0.5
      }));

    function paint(now) {
      const dt = last ? Math.min(48, now - last) : 16;
      last = now;

      ctx.clearRect(0, 0, width, height);

      const base = ctx.createRadialGradient(
        width * 0.5, height * 0.16, 0,
        width * 0.5, height * 0.52, Math.max(width, height) * 0.92
      );
      base.addColorStop(0, "rgba(38, 10, 16, 0.92)");
      base.addColorStop(0.55, "rgba(14, 5, 8, 0.95)");
      base.addColorStop(1, "rgba(5, 2, 3, 1)");
      ctx.fillStyle = base;
      ctx.fillRect(0, 0, width, height);

      const max = Math.max(94, Math.min(156, width * 0.19));
      const max2 = max * max;

      for (let i = 0; i < nodes.length; i += 1) {
        const node = nodes[i];
        if (running && motion) {
          node.x += node.vx * dt;
          node.y += node.vy * dt;
          if (node.x < -0.04) node.x = 1.04;
          if (node.x > 1.04) node.x = -0.04;
          if (node.y < -0.04) node.y = 1.04;
          if (node.y > 1.04) node.y = -0.04;
        }

        const x = node.x * width;
        const y = node.y * height;

        for (let j = i + 1; j < nodes.length; j += 1) {
          const other = nodes[j];
          const dx = (other.x - node.x) * width;
          const dy = (other.y - node.y) * height;
          const d2 = dx * dx + dy * dy;
          if (d2 > max2) continue;
          const alpha = (1 - Math.sqrt(d2) / max) * 0.2;
          ctx.strokeStyle = `rgba(255, 71, 87, ${alpha.toFixed(3)})`;
          ctx.lineWidth = 0.7;
          ctx.beginPath();
          ctx.moveTo(x, y);
          ctx.lineTo(other.x * width, other.y * height);
          ctx.stroke();
        }
      }

      for (const node of nodes) {
        const x = node.x * width;
        const y = node.y * height;
        ctx.fillStyle = `rgba(255, 201, 206, ${node.a.toFixed(3)})`;
        ctx.beginPath();
        ctx.arc(x, y, node.r, 0, Math.PI * 2);
        ctx.fill();
      }

      if (running) raf = requestAnimationFrame(paint);
    }

    function resize() {
      const dpr = Math.min(2, window.devicePixelRatio || 1);
      width = canvas.clientWidth || window.innerWidth;
      height = canvas.clientHeight || window.innerHeight;
      canvas.width = Math.round(width * dpr);
      canvas.height = Math.round(height * dpr);
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      const count = Math.max(24, Math.min(76, Math.round((width * height) / 12000)));
      nodes = seed(count);
      cancelAnimationFrame(raf);
      running = !reduce;
      last = 0;
      raf = requestAnimationFrame(paint);
    }

    function startLoop() {
      if (reduce || document.hidden || running) return;
      running = true;
      last = 0;
      raf = requestAnimationFrame(paint);
    }

    function goLive() {
      video.classList.add("is-live");
      running = false;
      cancelAnimationFrame(raf);
    }

    function tryPlay() {
      const attempt = video.play();
      if (attempt && typeof attempt.then === "function") {
        attempt.then(goLive).catch(() => {});
      }
    }

    video.addEventListener("playing", goLive, { once: true });
    video.addEventListener("loadeddata", tryPlay);
    video.addEventListener("canplay", () => {
      if (!video.paused) goLive();
    });
    video.addEventListener("error", () => {
      video.classList.remove("is-live");
      startLoop();
    });

    if (video.readyState >= 2) tryPlay();

    const kick = () => {
      tryPlay();
    };

    window.addEventListener("pointerdown", kick, { once: true, passive: true });
    window.addEventListener("touchstart", kick, { once: true, passive: true });

    if (window.matchMedia("(max-width: 640px)").matches) {
      const source = video.querySelector("source");
      if (source && source.src.indexOf("plexus.mp4") === -1) {
        source.src = "assets/media/plexus.mp4";
        video.load();
      }
    }

    window.setTimeout(() => {
      if (video.readyState < 2) video.classList.remove("is-live");
    }, 6000);

    document.addEventListener("visibilitychange", () => {
      if (document.hidden) {
        running = false;
        cancelAnimationFrame(raf);
      } else if (!video.classList.contains("is-live")) {
        startLoop();
      }
    });

    window.addEventListener("resize", resize, { passive: true });
    resize();

    backgroundApi = {
      setMotion(on) {
        motion = Boolean(on) && !reduce;
        if (!motion) {
          if (!video.paused) video.pause();
          video.classList.remove("is-live");
          startLoop();
          return;
        }
        last = 0;
        startLoop();
        tryPlay();
      },
    };
  }

  initBackground();

  boot();
})();
