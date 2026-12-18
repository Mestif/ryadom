import { createContext, useContext } from 'react';

export const LANGS = ['ru', 'en', 'es'] as const;
export type Lang = (typeof LANGS)[number];

/** Composition id for a language: the Russian ones keep their names, the others get a suffix. */
export const withLang = (id: string, lang: Lang) => (lang === 'ru' ? id : id + '-' + lang);

/** The app's display name on that language (CFBundleDisplayName in InfoPlist.xcstrings). */
export const appName: Record<Lang, string> = { ru: 'Рядом', en: 'Side by Side', es: 'En común' };

/** Where the logo and the name stand in the intro and the finale: longer names move left, clear of the phone. */
export const brandLayout: Record<Lang, { intro: number; outro: number; size: number }> = {
  ru: { intro: 538, outro: 533, size: 102 },
  en: { intro: 490, outro: 455, size: 92 },
  es: { intro: 520, outro: 480, size: 102 },
};

type Captions = {
  intro: string[];
  /** Scenes 1–7 in the order of `scenes`. */
  scenes: string[][];
  /** Scene 8: the change from day to evening. */
  dayEvening: string[];
};

/** Captions split into lines. */
export const captions: Record<Lang, Captions> = {
  ru: {
    intro: ['Семейные', 'деньги и дела'],
    scenes: [
      ['Весь месяц', 'перед глазами'],
      ['Расход', 'в три шага'],
      ['Платежи', 'из Apple Pay'],
      ['Куда уходят', 'деньги'],
      ['Семейный', 'календарь'],
      ['Общие', 'списки'],
      ['Главное', 'на экране'],
    ],
    dayEvening: ['Днём', 'и вечером'],
  },
  en: {
    intro: ['Family money', 'and plans'],
    scenes: [
      ['The whole month', 'at a glance'],
      ['An expense', 'in three steps'],
      ['Payments', 'from Apple Pay'],
      ['Where the', 'money goes'],
      ['Family', 'calendar'],
      ['Shared', 'lists'],
      ['What matters,', 'on your', 'Home Screen'],
    ],
    dayEvening: ['By day', 'and by evening'],
  },
  es: {
    intro: ['Dinero y planes', 'en familia'],
    scenes: [
      ['Todo el mes', 'de un vistazo'],
      ['Un gasto', 'en tres pasos'],
      ['Pagos desde', 'Apple Pay'],
      ['A dónde va', 'el dinero'],
      ['Calendario', 'familiar'],
      ['Listas', 'compartidas'],
      ['Lo importante,', 'en tu pantalla', 'de inicio'],
    ],
    dayEvening: ['De día', 'y de noche'],
  },
};

export const LangContext = createContext<Lang>('ru');
export const useLang = () => useContext(LangContext);
