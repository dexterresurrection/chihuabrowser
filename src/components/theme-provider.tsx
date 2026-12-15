"use client";

import {
  createContext,
  useContext,
  useEffect,
  useMemo,
  useState,
  useSyncExternalStore,
} from "react";
import {
  type BaseTheme,
  baseTheme,
  currentSkin,
  getLook,
  initLook,
  isDark,
  type LookSettings,
  type Skin,
  saveLook,
  subscribeLook,
} from "@/lib/look";

// Тема Chihua / Vice Antidetect — 12 тем набора дизайна (src/lib/look.ts): базовая тема, праздник и id темы оформления
// хранит программа в своих настройках. Этот провайдер читает их при запуске (страница ждёт, чтобы не мигнуть чужой
// темой), ставит тему установки Vice Antidetect и передаёт линию окну (заголовок, значок окна и трея).

interface AppSettings extends LookSettings {
  theme: string;
}

interface ThemeContextValue {
  /** Базовая тема: dark, ff7, vice-night, vice-day, light. */
  theme: BaseTheme;
  /** Тема оформления (null — набор дизайна не загрузился). */
  skin: Skin | null;
  dark: boolean;
}

const ThemeContext = createContext<ThemeContextValue>({
  theme: "dark",
  skin: null,
  dark: true,
});

export function useTheme() {
  return useContext(ThemeContext);
}

const VICE_BASES = ["vice-night", "vice-day"];

export function isViceTheme(theme: string | null | undefined): boolean {
  return !!theme && VICE_BASES.includes(theme);
}

let version = 0;
function snapshot() {
  return version;
}
function subscribe(f: () => void) {
  return subscribeLook(() => {
    version++;
    f();
  });
}

export function CustomThemeProvider({
  children,
}: {
  children: React.ReactNode;
}) {
  const [isLoading, setIsLoading] = useState(true);
  const v = useSyncExternalStore(subscribe, snapshot, snapshot);

  // Линия (Chihua ↔ Vice Antidetect) идёт за темой: заголовок окна и подсказка значка в трее
  useEffect(() => {
    const onLine = (e: Event) => {
      const line =
        (e as CustomEvent<string>).detail === "vice" ? "vice" : "cloud";
      void import("@tauri-apps/api/core")
        .then(({ invoke }) => invoke("apply_line", { line }))
        .catch(() => undefined);
    };
    window.addEventListener("chihua-line", onLine);
    return () => window.removeEventListener("chihua-line", onLine);
  }, []);

  // Выбор из настроек программы
  useEffect(() => {
    const load = async () => {
      let settings: AppSettings = { theme: "dark" };
      try {
        const { invoke } = await import("@tauri-apps/api/core");
        settings = await invoke<AppSettings>("get_app_settings");
        // Тема установки: установщик Vice Antidetect кладёт рядом с программой brand.json с линией vice. Один раз для
        // каждой линии ставим её тему по умолчанию; выбор, сделанный после этого, не трогаем.
        try {
          const brand = await invoke<{ line: string; theme: string }>(
            "get_brand",
          );
          const key = `chihua-brand-default-${brand.line}`;
          if (brand.line && !localStorage.getItem(key)) {
            localStorage.setItem(key, "1");
            const now = baseTheme(settings.theme);
            const want: BaseTheme =
              brand.line === "vice"
                ? isViceTheme(brand.theme)
                  ? (brand.theme as BaseTheme)
                  : "vice-night"
                : isViceTheme(now)
                  ? "dark"
                  : now;
            if (want !== now) {
              settings = { ...settings, theme: want, season: "off", skin: "" };
              saveLook({ theme: want, season: "off", skin: "" });
            }
          }
        } catch {
          // старая сборка без get_brand
        }
      } catch (error) {
        console.warn("Failed to load theme settings; default theme:", error);
      }
      initLook(settings);
      setIsLoading(false);
    };
    void load();
  }, []);

  // «Как в системе» из прежних версий: пока человек не выбрал тему сам, следуем системе
  useEffect(() => {
    if (isLoading) return;
    const mq = window.matchMedia("(prefers-color-scheme: dark)");
    const handler = () => {
      void import("@tauri-apps/api/core")
        .then(({ invoke }) => invoke<AppSettings>("get_app_settings"))
        .then((s) => {
          if (s.theme === "system") initLook(s);
        })
        .catch(() => undefined);
    };
    mq.addEventListener("change", handler);
    return () => mq.removeEventListener("change", handler);
  }, [isLoading]);

  // biome-ignore lint/correctness/useExhaustiveDependencies: v — версия выбора (подписка на набор дизайна)
  const value = useMemo<ThemeContextValue>(
    () => ({ theme: getLook().theme, skin: currentSkin(), dark: isDark() }),
    [v],
  );

  if (isLoading) {
    return null;
  }

  return (
    <ThemeContext.Provider value={value}>{children}</ThemeContext.Provider>
  );
}
