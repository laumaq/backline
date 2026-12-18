// i18n léger (sans restructuration des routes) : dictionnaires par langue,
// provider React, hook useI18n() et sélecteur de langue. Le choix est
// persisté en localStorage ("backline.locale"), défaut = langue du navigateur.

"use client";

import {
  createContext,
  useCallback,
  useContext,
  useState,
  type ReactNode,
} from "react";
import type { Messages } from "./messages";
import fr from "./locales/fr";
import en from "./locales/en";
import de from "./locales/de";
import es from "./locales/es";
import nl from "./locales/nl";
import it from "./locales/it";
import pl from "./locales/pl";

export const LOCALES = ["fr", "en", "de", "es", "nl", "it", "pl"] as const;
export type Locale = (typeof LOCALES)[number];

export const LOCALE_LABELS: Record<Locale, string> = {
  fr: "FR",
  en: "EN",
  de: "DE",
  es: "ES",
  nl: "NL",
  it: "IT",
  pl: "PL",
};

const DICTS: Record<Locale, Messages> = { fr, en, de, es, nl, it, pl };

const LOCALE_KEY = "backline.locale";

const detectLocale = (): Locale => {
  if (typeof window === "undefined") return "fr";
  const saved = window.localStorage.getItem(LOCALE_KEY);
  if (saved && (LOCALES as readonly string[]).includes(saved)) return saved as Locale;
  const nav = (navigator.language || "fr").slice(0, 2).toLowerCase();
  return (LOCALES as readonly string[]).includes(nav) ? (nav as Locale) : "fr";
};

type Ctx = {
  locale: Locale;
  setLocale: (l: Locale) => void;
  t: (key: string, params?: Record<string, string | number>) => string;
};

const I18nCtx = createContext<Ctx>({ locale: "fr", setLocale: () => {}, t: (k) => k });

const lookup = (dict: Messages, key: string): string | undefined => {
  const parts = key.split(".");
  let cur: unknown = dict;
  for (const p of parts) {
    if (cur == null || typeof cur !== "object") return undefined;
    cur = (cur as Record<string, unknown>)[p];
  }
  return typeof cur === "string" ? cur : undefined;
};

export function I18nProvider({ children }: { children: ReactNode }) {
  // Détection paresseuse (SSR-safe : detectLocale retourne "fr" hors navigateur).
  const [locale, setLocaleState] = useState<Locale>(() => detectLocale());

  const setLocale = useCallback((l: Locale) => {
    window.localStorage.setItem(LOCALE_KEY, l);
    setLocaleState(l);
  }, []);

  const t = useCallback(
    (key: string, params?: Record<string, string | number>) => {
      const dict = DICTS[locale] ?? fr;
      let s = lookup(dict, key) ?? lookup(fr, key) ?? key;
      if (params) {
        for (const [k, v] of Object.entries(params)) {
          s = s.replaceAll(`{${k}}`, String(v));
        }
      }
      return s;
    },
    [locale]
  );

  return (
    <I18nCtx.Provider value={{ locale, setLocale, t }}>{children}</I18nCtx.Provider>
  );
}

export const useI18n = () => useContext(I18nCtx);

/** Sélecteur de langue (boutons FR/EN/DE/…). */
export function LocaleSwitcher() {
  const { locale, setLocale } = useI18n();
  return (
    <span className="flex gap-1 text-xs">
      {LOCALES.map((l) => (
        <button
          key={l}
          onClick={() => setLocale(l)}
          className={`rounded border px-1.5 py-0.5 ${
            locale === l
              ? "border-blue-600 text-blue-600 dark:border-blue-400 dark:text-blue-400"
              : "border-zinc-300 text-zinc-500 dark:border-zinc-700"
          }`}
        >
          {LOCALE_LABELS[l]}
        </button>
      ))}
    </span>
  );
}
