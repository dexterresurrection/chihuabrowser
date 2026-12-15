import i18n from "i18next";
import { initReactI18next } from "react-i18next";

import en from "./locales/en.json";
import es from "./locales/es.json";
import fr from "./locales/fr.json";
import ja from "./locales/ja.json";
import ko from "./locales/ko.json";
import pt from "./locales/pt.json";
import ru from "./locales/ru.json";
import vi from "./locales/vi.json";
import zh from "./locales/zh.json";

export const SUPPORTED_LANGUAGES = [
  { code: "en", name: "English", nativeName: "English" },
  { code: "es", name: "Spanish", nativeName: "Español" },
  { code: "pt", name: "Portuguese", nativeName: "Português" },
  { code: "fr", name: "French", nativeName: "Français" },
  { code: "zh", name: "Chinese", nativeName: "中文" },
  { code: "ja", name: "Japanese", nativeName: "日本語" },
  { code: "ko", name: "Korean", nativeName: "한국어" },
  { code: "ru", name: "Russian", nativeName: "Русский" },
  { code: "vi", name: "Vietnamese", nativeName: "Tiếng Việt" },
] as const;

export type SupportedLanguage = (typeof SUPPORTED_LANGUAGES)[number]["code"];

export const LANGUAGE_FALLBACKS: Record<string, string[]> = {
  uk: ["ru", "en"],
  be: ["ru", "en"],
  "zh-TW": ["zh", "en"],
  "zh-CN": ["zh", "en"],
  "zh-HK": ["zh", "en"],
  "pt-BR": ["pt", "en"],
  "pt-PT": ["pt", "en"],
  "es-MX": ["es", "en"],
  "es-AR": ["es", "en"],
  "es-ES": ["es", "en"],
  "fr-CA": ["fr", "en"],
  "fr-FR": ["fr", "en"],
  "vi-VN": ["vi", "en"],
};

export function getLanguageWithFallback(systemLocale: string): string {
  const baseLanguage = systemLocale.split(/[-_]/)[0].toLowerCase();

  if (SUPPORTED_LANGUAGES.some((lang) => lang.code === baseLanguage)) {
    return baseLanguage;
  }

  if (LANGUAGE_FALLBACKS[systemLocale]) {
    return LANGUAGE_FALLBACKS[systemLocale][0];
  }

  if (LANGUAGE_FALLBACKS[baseLanguage]) {
    return LANGUAGE_FALLBACKS[baseLanguage][0];
  }

  return "en";
}

const resources = {
  en: { translation: en },
  es: { translation: es },
  pt: { translation: pt },
  fr: { translation: fr },
  zh: { translation: zh },
  ja: { translation: ja },
  ko: { translation: ko },
  ru: { translation: ru },
  vi: { translation: vi },
};

// Линия Vice Antidetect (Vice-темы): названия продуктов во всех строках по-Vice. Тексты переводов не дублируем —
// подменяем имена на выходе. Линию ставит theme-provider (класс vice на <html>, событие chihua-line).
const VICE_NAMES: [RegExp, string][] = [
  [/Chihua Browser/g, "Vice Antidetect"],
  [/Cloud VPN/g, "Vice VPN"],
  [/Cloud Browser/g, "Vice Browser"],
  [/Cloud Mail/g, "Vice Mail"],
  [/Cloud Messenger/g, "Vice Me"],
  [/Cloud Social/g, "Vice Vibe"],
  [/Cloud Wallet/g, "Vice Wallet"],
  [/Cloud Zapret/g, "Vice Zapret DPI"],
];
let viceLine =
  typeof document !== "undefined" &&
  document.documentElement.classList.contains("vice");

export function viceNames(text: string): string {
  return VICE_NAMES.reduce((s, [re, name]) => s.replace(re, name), text);
}

i18n.use({
  type: "postProcessor",
  name: "line",
  process: (value: string) => (viceLine ? viceNames(value) : value),
});

i18n.use(initReactI18next).init({
  resources,
  lng: "en",
  fallbackLng: "en",
  postProcess: ["line"],
  interpolation: {
    escapeValue: false,
  },
  react: {
    useSuspense: false,
  },
});

if (typeof document !== "undefined") {
  // язык страницы — и для набора дизайна (лист «Оформление», кнопка темы подписаны по-русски или по-английски)
  i18n.on("languageChanged", (lng) => {
    if (lng && document.documentElement.lang !== lng)
      document.documentElement.lang = lng;
  });
}

if (typeof window !== "undefined") {
  window.addEventListener("chihua-line", (e) => {
    const vice = (e as CustomEvent<string>).detail === "vice";
    if (vice === viceLine) return;
    viceLine = vice;
    // react-i18next перерисовывает подписчиков на смену языка — так же и на смену линии
    i18n.emit("languageChanged", i18n.language);
  });
}

export default i18n;
