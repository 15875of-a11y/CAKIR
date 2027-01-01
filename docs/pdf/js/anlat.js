// "Sade anlat": seçilen yeri kısa ve sade açıklar. ÇAKIR'da kayıtlı kendi Gemini anahtarın kullanılır;
// anahtar yalnızca bu tarayıcıdadır, seçtiğin metin yalnızca düğmeye basınca gönderilir.
import { pencere, tost } from "./arayuz.js";
import { el, kopyala } from "./util.js";

const KEY = "cakir-gemini-key", MODEL = "cakir-gemini-model";
const API = "https://generativelanguage.googleapis.com/v1beta/";
const anahtar = () => { try { return localStorage.getItem(KEY) || ""; } catch { return ""; } };
export const anlatVar = () => !!anahtar();

async function model(key) {
  const c = localStorage.getItem(MODEL);
  if (c) return c;
  let best = "gemini-2.5-flash", v = 0;
  try {
    const r = await fetch(API + "models?pageSize=200", { headers: { "x-goog-api-key": key } });
    if (r.ok) for (const m of (await r.json()).models || []) {
      const mm = /^models\/(gemini-(\d+(?:\.\d+)?)-flash)$/.exec(m.name || "");
      if (mm && (m.supportedGenerationMethods || []).includes("generateContent") && +mm[2] > v) { v = +mm[2]; best = mm[1]; }
    }
  } catch {}
  localStorage.setItem(MODEL, best);
  return best;
}

async function sor(text) {
  const key = anahtar(), m = await model(key);
  const prompt = "Aşağıdaki metin, YKS'ye hazırlanan bir lise öğrencisinin PDF'inden seçtiği bölüm. " +
    "Ne demek istediğini sade Türkçe ile en fazla 5 kısa cümlede anlat. Bir kural, formül ya da yapılacak iş varsa son cümlede söyle. " +
    "Metinde olmayan bilgiyi uydurma, emin değilsen söyle. Başlık, madde işareti, yıldız kullanma.\n\nMetin:\n" + text.slice(0, 4000);
  const r = await fetch(API + `models/${m}:generateContent`, {
    method: "POST", headers: { "content-type": "application/json", "x-goog-api-key": key },
    body: JSON.stringify({ contents: [{ role: "user", parts: [{ text: prompt }] }], generationConfig: { temperature: 0.3 } }),
  });
  if (!r.ok) {
    if (r.status === 404) localStorage.removeItem(MODEL);
    throw new Error(r.status === 429 ? "Günlük ücretsiz hakkın dolmuş olabilir; biraz sonra yeniden dene." : r.status === 400 || r.status === 403 ? "Anahtar kabul edilmedi. ÇAKIR'da Soru çöz bölümünden yenileyebilirsin." : `Şu an yanıt alınamadı (${r.status}).`);
  }
  const j = await r.json(), t = (j.candidates?.[0]?.content?.parts || []).map((p) => p.text || "").join("").replace(/\*\*/g, "").trim();
  if (!t) throw new Error("Boş yanıt geldi, yeniden dene.");
  return t;
}

export function anlat(text, { not }) {
  const out = el("div", { style: "min-height:96px;white-space:pre-wrap;font-size:15px;line-height:1.6;user-select:text" }, "Okuyorum…");
  let son = "";
  const bitir = pencere({
    baslik: "Sade anlat", alt: "“" + (text.length > 160 ? text.slice(0, 158) + "…" : text) + "”", govde: out,
    dugmeler: [
      { ad: "Kopyala", simge: "kopya", yap: async () => { if (son && await kopyala(son)) tost("Kopyalandı", { simge: "kopya" }); return false; } },
      { ad: "Nota ekle", simge: "not", ana: true, yap: () => { if (!son) return false; not(son); } },
    ],
  });
  sor(text).then((t) => { son = t; out.textContent = t; }, (e) => { out.textContent = e.message === "Failed to fetch" ? "İnternet bağlantısı yok gibi görünüyor." : e.message; });
  return bitir;
}
