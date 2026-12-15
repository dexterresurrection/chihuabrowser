// Оформление Chihua / Vice Antidetect — 12 тем набора дизайна, как в Vice Me (владелец 15.12.2026: «приведём все наши
// приложения к единому виду»). Файлы набора лежат без правок в public/cv/ и подключаются в <head> (app/layout.tsx):
// cv-theme.js (кнопка темы, передача темы модулям), cv-xmas.js (праздник), cv-skins.js (12 тем: небо с движением и
// сценой, стекло окон, акценты, лист «Оформление»).
//
// Тема = базовая тема (dark, ff7, vice-night, vice-day, light — её знают модули и плашки, по ней идёт линия
// Chihua ↔ Vice Antidetect) + праздник + id темы оформления. Все три значения хранит программа — в своих настройках
// (Tauri, app_settings.json, команда save_look), а не в localStorage страницы. Одно действие человека (тема из листа
// меняет тему, праздник и id сразу) — один вызов save_look.
//
// Кнопка темы (CvTheme.button): нажатие — следующая из 12, долгое (или правая кнопка) — лист «Оформление»
// (CvSkins.picker), он же — из «Настройки → Внешний вид».

export type BaseTheme = "dark" | "ff7" | "vice-night" | "vice-day" | "light";

const BASES: BaseTheme[] = ["dark", "ff7", "vice-night", "vice-day", "light"];

export interface Skin {
  id: string;
  ru: string;
  en: string;
  base: BaseTheme;
  xmas: boolean;
  dark: boolean;
  sky: string[];
  accent: string;
  accent2: string;
  text: string;
  dim: string;
}

interface CvThemeApi {
  use(o: {
    get: () => string;
    set: (id: string) => void;
    themes?: string[];
    xmas?: boolean;
  }): void;
  apply(id: string): void;
  changed(): void;
  get(): string;
  hosted(): boolean;
  withTheme(url: string): string;
  button(
    el: HTMLElement,
    o?: { className?: string },
  ): { el: HTMLButtonElement; update(): void; destroy(): void };
}

interface CvSeasonApi {
  use(o: {
    get: () => string;
    set: (m: string) => void;
    getFx: () => boolean;
    setFx: (on: boolean) => void;
    getGreet: () => string;
    setGreet: (v: string) => void;
  }): void;
  active(): boolean;
  start(o: {
    garland?: HTMLElement | false | "top";
    snow?: boolean;
    greet?: boolean;
  }): void;
  onChange(fn: () => void): () => void;
}

interface CvSkinsApi {
  use(o: { get: () => string | null; set: (id: string) => void }): void;
  current(): Skin;
  byId(id: string): Skin | null;
  title(s: Skin): string;
  background(
    el?: HTMLElement,
    o?: { skin?: string; still?: boolean },
  ): { el: HTMLElement; destroy(): void };
  picker(o?: { onPick?: (s: Skin) => void }): { close(): void } | undefined;
  onChange(fn: (s: Skin) => void): () => void;
}

interface CvXmasApi {
  snow(on: boolean): void;
}

declare global {
  interface Window {
    CvTheme?: CvThemeApi;
    CvSeason?: CvSeasonApi;
    CvSkins?: CvSkinsApi;
    CvXmas?: CvXmasApi;
  }
}

/** Выбор человека, как он лежит в настройках программы. */
export interface Look {
  theme: BaseTheme;
  season: "on" | "off";
  fx: boolean;
  skin: string;
  greet: string;
}

/** Поля настроек программы (AppSettings в src-tauri/src/settings_manager.rs). */
export interface LookSettings {
  theme?: string | null;
  season?: string | null;
  season_fx?: boolean | null;
  skin?: string | null;
  season_greet?: string | null;
}

const look: Look = {
  theme: "dark",
  season: "off",
  fx: true,
  skin: "",
  greet: "",
};

function systemDark(): boolean {
  try {
    return window.matchMedia("(prefers-color-scheme: dark)").matches;
  } catch {
    return true;
  }
}

/** Базовая тема из настроек. Прежние значения Chihua: «system» — как в системе, «custom» (свои цвета) — тёмная. */
export function baseTheme(value: string | null | undefined): BaseTheme {
  if (value && (BASES as string[]).includes(value)) return value as BaseTheme;
  if (value === "system") return systemDark() ? "dark" : "light";
  return "dark";
}

// ── сохранение: всё, что выбрано одним действием, — одним вызовом save_look ──
let queue: Record<string, string | boolean> = {};
let timer = 0;
let busy = false;

async function flush() {
  timer = 0;
  if (busy) {
    timer = window.setTimeout(() => void flush(), 120);
    return;
  }
  const part = queue;
  queue = {};
  if (Object.keys(part).length === 0) return;
  busy = true;
  try {
    const { invoke } = await import("@tauri-apps/api/core");
    await invoke("save_look", { look: part });
  } catch (e) {
    // не записалось — уйдёт со следующим выбором
    for (const k of Object.keys(part)) if (!(k in queue)) queue[k] = part[k];
    console.warn("save_look:", e);
  } finally {
    busy = false;
  }
}

function save(part: Record<string, string | boolean>) {
  Object.assign(queue, part);
  if (!timer) timer = window.setTimeout(() => void flush(), 0);
}

/** Запомнить тему в настройках программы сразу (тема установки Vice Antidetect). */
export function saveLook(part: Partial<Look>) {
  const out: Record<string, string | boolean> = {};
  if (part.theme) {
    look.theme = part.theme;
    out.theme = part.theme;
  }
  if (part.season) {
    look.season = part.season;
    out.season = part.season;
  }
  if (part.skin !== undefined) {
    look.skin = part.skin;
    out.skin = part.skin;
  }
  save(out);
}

// ── классы на <html> и линия ──
let lastLine = "";

function applyTheme(theme: BaseTheme) {
  const C = window.CvTheme;
  if (C) C.apply(theme);
  else {
    // набор не загрузился: те же классы, что ставит CvTheme.apply
    const r = document.documentElement;
    const dark = theme !== "vice-day" && theme !== "light";
    for (const c of ["dark", "light", "ff7", "vice", "vice-night", "vice-day"])
      r.classList.remove(c);
    r.classList.add(dark ? "dark" : "light");
    if (theme === "ff7") r.classList.add("ff7");
    if (theme.startsWith("vice")) r.classList.add("vice", theme);
    r.setAttribute("data-theme", theme);
    r.style.colorScheme = dark ? "dark" : "light";
  }
  // загрузчики набора в темах Vice — маслкар и катер; чихуахуа (на гидроцикле) — талисман Chihua, не Vice-линии
  delete document.documentElement.dataset.brand;
  // линия (Chihua ↔ Vice Antidetect) идёт за базовой темой: имена в полосе слева, заголовок и значок окна
  const line = theme.startsWith("vice") ? "vice" : "cloud";
  if (line !== lastLine) {
    lastLine = line;
    window.dispatchEvent(new CustomEvent("chihua-line", { detail: line }));
  }
}

// ── подписчики React ──
type Listener = () => void;
const listeners = new Set<Listener>();
function notify() {
  for (const f of listeners) f();
}
export function subscribeLook(f: Listener): () => void {
  listeners.add(f);
  return () => {
    listeners.delete(f);
  };
}

/** Тема оформления сейчас (null — набор не загрузился). */
export function currentSkin(): Skin | null {
  return window.CvSkins ? window.CvSkins.current() : null;
}

/** Тёмная ли тема сейчас (тосты, системные элементы). */
export function isDark(): boolean {
  const s = currentSkin();
  if (s) return s.dark;
  return look.theme !== "vice-day" && look.theme !== "light";
}

export function getLook(): Readonly<Look> {
  return look;
}

let started = false;

/** Выбор из настроек программы → набор дизайна. Вызывается один раз, до первой отрисовки страницы. */
export function initLook(s: LookSettings) {
  look.theme = baseTheme(s.theme);
  look.season = s.season === "on" ? "on" : "off";
  look.fx = s.season_fx !== false;
  look.skin = s.skin || "";
  look.greet = s.season_greet || "";
  const C = window.CvTheme;
  const S = window.CvSeason;
  const K = window.CvSkins;
  if (!started) {
    started = true;
    C?.use({
      get: () => look.theme,
      set: (id) => {
        const t = baseTheme(id);
        look.theme = t;
        save({ theme: t });
        applyTheme(t);
      },
    });
    S?.use({
      get: () => look.season,
      set: (m) => {
        look.season = m === "on" ? "on" : "off";
        save({ season: look.season });
      },
      getFx: () => look.fx,
      setFx: (on) => {
        look.fx = !!on;
        save({ season_fx: look.fx });
      },
      getGreet: () => look.greet,
      setGreet: (v) => {
        look.greet = String(v);
        save({ season_greet: look.greet });
      },
    });
    K?.use({
      get: () => look.skin || null,
      set: (id) => {
        look.skin = id;
        save({ skin: id });
      },
    });
    K?.onChange(() => {
      snow();
      notify();
    });
    S?.onChange(() => snow());
    document.addEventListener("cv-theme", () => notify());
    watchOverlays();
  } else {
    C?.changed();
  }
  applyTheme(look.theme);
  notify();
}

// ── фон темы: небо, движение, сцена внизу — слой под всей страницей ──
let bg: { destroy(): void } | null = null;
let bgMoving: boolean | null = null;
let lookPage = "profiles";
let seasonStarted = false;

/** На главном экране (список профилей) — с движением; на «рабочих» страницах (настройки, прокси…) — без него. */
export function setLookPage(page: string) {
  lookPage = page;
  const moving = page === "profiles";
  const K = window.CvSkins;
  if (K && bgMoving !== moving) {
    bg?.destroy();
    bg = K.background(undefined, moving ? undefined : { still: true });
    bgMoving = moving;
  }
  snow();
}

// ── праздник: гирлянда под шапкой, снег — только над списком профилей, не над окнами ввода ──

export function startSeason(header: HTMLElement | null) {
  const S = window.CvSeason;
  if (!S || seasonStarted) return;
  seasonStarted = true;
  S.start({ garland: header ?? "top", snow: true, greet: true });
  snow();
}

function busyScreen(): boolean {
  return !!document.querySelector(
    '[data-slot="dialog-content"], .cvsk-sheet-wrap',
  );
}

function snow() {
  const S = window.CvSeason;
  const X = window.CvXmas;
  if (!S || !X || !seasonStarted) return;
  X.snow(S.active() && lookPage === "profiles" && !busyScreen());
}

// Модули сервисов — отдельные окна поверх страницы: пока открыт лист «Оформление», их прячем (как меню полосы).
// Окна ввода (диалоги) и лист — без снега.
function watchOverlays() {
  let sheet = false;
  const mo = new MutationObserver(() => {
    const now = !!document.querySelector(".cvsk-sheet-wrap");
    if (now !== sheet) {
      sheet = now;
      window.dispatchEvent(new CustomEvent("chihua-overlay", { detail: now }));
    }
    snow();
  });
  mo.observe(document.body, { childList: true });
}

/** Лист «Оформление» (12 живых карточек по группам «Vice» и «Классические»). */
export function openLookPicker() {
  window.CvSkins?.picker();
}

/** Адрес модуля с темой хоста: ?cv_theme=&cv_season=&cv_skin= (кабинет, почта). */
export function withLook(url: string): string {
  if (window.CvTheme) return window.CvTheme.withTheme(url);
  return `${url}${url.includes("?") ? "&" : "?"}cv_theme=${look.theme}`;
}

/** Тема хоста для открытых модулей: базовая тема, праздник и id (Rust: service_view_theme). */
export function hostLook(): { theme: string; season: string; skin?: string } {
  const S = window.CvSeason;
  const s = currentSkin();
  return {
    theme: window.CvTheme ? window.CvTheme.get() : look.theme,
    season: S?.active() ? "xmas" : "none",
    ...(s ? { skin: s.id } : {}),
  };
}
