import type { PenProfile } from './gcode';

export interface PenTypeInfo { value: PenProfile['type']; label: string; short: string; feed: number; downDelay: number; width: number; tip: string }

/** Pen kinds with sensible defaults: speed (mm/min), wait after pen-down (s), stroke width (mm). */
export const PEN_TYPES: PenTypeInfo[] = [
  { value: 'ballpoint', label: 'Tükenmez kalem', short: 'Tükenmez', feed: 2000, downDelay: 0.2, width: 0.5, tip: 'Hafif bastırınca daha koyu yazar. Orta hız.' },
  { value: 'gel', label: 'Jel kalem', short: 'Jel', feed: 1500, downDelay: 0.25, width: 0.7, tip: 'Hızlı gidince mürekkep atlar: yavaş çizilir.' },
  { value: 'fineliner', label: 'Fineliner / teknik kalem', short: 'Fineliner', feed: 3000, downDelay: 0.15, width: 0.4, tip: 'Hafif dokunması yeter, hızlı çizebilir.' },
  { value: 'marker', label: 'Keçeli / marker', short: 'Keçeli', feed: 3000, downDelay: 0.3, width: 1.0, tip: 'Kalın çizer; dolgularda çizgi aralığı geniş tutulur.' },
  { value: 'pencil', label: 'Kurşun kalem', short: 'Kurşun', feed: 2000, downDelay: 0.15, width: 0.5, tip: 'Biraz bastırmak gerekir, uç aşındıkça çizgi kalınlaşır.' },
  { value: 'brush', label: 'Fırça uç', short: 'Fırça', feed: 1000, downDelay: 0.35, width: 1.5, tip: 'Çok yavaş çizilir, inince mürekkebin oturması beklenir.' },
];
export const penType = (t: PenProfile['type']) => PEN_TYPES.find((x) => x.value === t) ?? PEN_TYPES[0];
/** Apply a pen kind's defaults to a pen profile. */
export const withPenType = (p: PenProfile, t: PenProfile['type']): PenProfile => { const i = penType(t); return { ...p, type: t, drawFeed: i.feed, downDelay: i.downDelay, width: i.width }; };
