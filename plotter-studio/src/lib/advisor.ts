import type { Obj } from './objects';
import { objBounds } from './objects';
import type { MachineProfile, PenProfile, Stats } from './gcode';
import { machineToPaper } from './gcode';

export interface Tip { level: 'ok' | 'info' | 'warn' | 'err'; title: string; text: string; objId?: string }

const penSpeed: Record<PenProfile['type'], [number, string]> = {
  fineliner: [3500, 'Fineliner'], gel: [1800, 'Jel kalem'], ballpoint: [2500, 'Tükenmez'], marker: [4000, 'Keçeli/marker'], pencil: [2500, 'Kurşun kalem'], brush: [1200, 'Fırça uç'],
};

export function advise(objs: Obj[], pens: PenProfile[], m: MachineProfile, paperW: number, paperH: number, stats: Stats | null, margin: number): Tip[] {
  const tips: Tip[] = [];
  const toP = machineToPaper(m, paperW, paperH);
  const a = toP(0, 0), b = toP(m.bedW, m.bedH);
  const bed = { minX: Math.min(a[0], b[0]), minY: Math.min(a[1], b[1]), maxX: Math.max(a[0], b[0]), maxY: Math.max(a[1], b[1]) };
  if (!objs.length) { tips.push({ level: 'info', title: 'Başlamak için bir şey ekle', text: 'Sol panelden yazı, görsel, SVG, şekil ekleyebilir ya da G-code yapıştırabilirsin.' }); return tips; }
  for (const o of objs) {
    if (!o.visible) continue;
    const pen = pens.find((p) => p.id === o.penId) ?? pens[0];
    const w = pen?.width ?? 0.5;
    const bb = objBounds(o, w);
    if (bb.minX < -0.01 || bb.minY < -0.01 || bb.maxX > paperW + 0.01 || bb.maxY > paperH + 0.01)
      tips.push({ level: 'warn', title: `“${o.name}” kâğıttan taşıyor`, text: 'Taşan kısımlar kırpılacak. Nesneyi seçip “Kâğıda sığdır” veya “Ortala” kullan.', objId: o.id });
    else if (margin > 0 && (bb.minX < margin || bb.minY < margin || bb.maxX > paperW - margin || bb.maxY > paperH - margin))
      tips.push({ level: 'info', title: `“${o.name}” kenar boşluğuna giriyor`, text: `${margin} mm kenar boşluğu dışındaki kısım kırpılacak.`, objId: o.id });
    if (bb.minX < bed.minX || bb.minY < bed.minY || bb.maxX > bed.maxX || bb.maxY > bed.maxY)
      tips.push({ level: 'err', title: `“${o.name}” makine alanının dışında`, text: `Makinenin gidebileceği alan ${m.bedW}×${m.bedH} mm. soft_limits açıkken makine bu bölgeye gitmez — kâğıt ofsetini veya konumu düzelt.`, objId: o.id });
    if (o.kind === 'text') {
      const h = o.size * o.scale;
      const minH = Math.max(2.5, w * 8);
      if (h < minH) tips.push({ level: 'warn', title: 'Yazı kalem için çok küçük', text: `${pen.name} (${w} mm uç) ile harfler ${h.toFixed(1)} mm yükseklikte birbirine girer. En az ${minH.toFixed(1)} mm önerilir.`, objId: o.id });
      if (o.fontType === 'ttf' && !o.fill && o.outline) tips.push({ level: 'info', title: 'Dış hat fontu', text: 'TTF fontlar sadece dış hat olarak çizilir. Dolu görünüm için “Dolgu”yu aç ya da tek çizgili (Hershey) fontları kullan — kalem için en temiz sonuç onlarda.', objId: o.id });
      if (o.weight > 1 && h < 5) tips.push({ level: 'info', title: 'Kalınlık + küçük yazı', text: 'Küçük yazılarda kalınlık geçişleri harfleri doldurabilir. Kalınlığı 1 yap veya daha kalın uçlu kalem seç.', objId: o.id });
    }
    if ((o.kind === 'image') && o.params.density > 85) tips.push({ level: 'warn', title: 'Dolgu çok sık', text: 'Çizgiler üst üste biner, kâğıt ıslanıp yırtılabilir. %40–70 arası genelde en iyisidir.', objId: o.id });
    if ('fill' in o && o.fill && o.fillDensity > 90) tips.push({ level: 'warn', title: 'Dolgu çok sık', text: 'Çizgi aralığı kalem kalınlığından az. %60–80 genelde yeterli dolu görünür.', objId: o.id });
  }
  const used = new Set(objs.map((o) => o.penId));
  for (const p of pens.filter((x) => used.has(x.id))) {
    const [max, label] = penSpeed[p.type];
    const f = p.drawFeed ?? m.drawFeed;
    if (f > max) tips.push({ level: 'warn', title: `${p.name}: hız yüksek`, text: `${label} için ${max} mm/dk üstünde mürekkep atlayabilir/çizgi kesik çıkar. Kalem ayarından hızı düşür.` });
    if (p.lifeMeters > 0 && p.usedMeters / p.lifeMeters > 0.85) tips.push({ level: 'warn', title: `${p.name} bitmek üzere`, text: `Tahmini ömrünün %${Math.round((p.usedMeters / p.lifeMeters) * 100)}’i kullanıldı. Uzun bir işe başlamadan yedek kalem hazırla.` });
  }
  if (used.size > 1) tips.push({ level: 'info', title: `${used.size} farklı kalem`, text: 'Kalemler sırayla çizilir; her renk geçişinde makine köşeye gelir ve bekler (M0). Kalemi değiştirip “Devam” de.' });
  if (stats) {
    if (stats.timeSec > 3600) tips.push({ level: 'info', title: 'Uzun iş', text: 'Bir saatten uzun sürecek. Dolguyu azaltmak veya “Tarama” yerine “Dış hat” kullanmak süreyi ciddi kısaltır.' });
    if (stats.penLifts > 3000) tips.push({ level: 'warn', title: 'Çok fazla kalem kaldırma', text: `${stats.penLifts} kez kalem kalkacak; servo yorulur ve süre uzar. Görselde detay/eşik ayarını düşür veya “Birleştirme toleransı”nı artır.` });
    if (stats.travelMm > stats.drawMm * 1.5 && stats.drawMm > 0) tips.push({ level: 'info', title: 'Boşta gidiş fazla', text: '“Yol optimizasyonu” açık olsun; ters yönde çizime izin vermek boşta gidişi azaltır.' });
  }
  if (m.accel > 200) tips.push({ level: 'info', title: 'İvme yüksek', text: 'Köşelerden ses geliyor ve çizgiler kayıyorsa önce ivmeyi düşür, hızı değil (200 → 120).' });
  if (m.penDownDelay < 0.08) tips.push({ level: 'warn', title: 'Kalem iniş beklemesi kısa', text: 'Servo inmeden çizim başlarsa çizgilerin başı eksik çıkar. 0.1–0.2 sn önerilir.' });
  if (!tips.some((t) => t.level === 'warn' || t.level === 'err')) tips.unshift({ level: 'ok', title: 'Her şey yolunda', text: 'Tasarım kâğıda sığıyor ve ayarlar uygun görünüyor. Çizmeye hazırsın!' });
  return tips;
}

export const checklist = [
  'Makineyi aç, Wi-Fi’ye (FluidNC) bağlan ve “Bağlan” de.',
  'Önce Home al ($H). Home almadan makine alarm verir ve çizime başlamaz.',
  'Home sonrası kafa köşeye gider ve kalemi indirir: kalemi kâğıda hafif bastırarak tak.',
  'Kâğıdı yerleştir, “Çerçeve turu” ile kalem yukarıdayken kâğıdın doğru yerde olduğunu kontrol et.',
  'Gönder ve çiz! Sorun olursa “Duraklat” ya da “Durdur”.',
];
