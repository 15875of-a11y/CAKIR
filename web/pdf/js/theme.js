// Tema: ÇAKIR uygulamasındaki renklerin aynısı (lib/theme.dart). Uygulamada tema ya da renk
// değişince burası da kendiliğinden değişir. Sayfa çizilmeden önce çalışsın diye düz betiktir.
(function () {
  'use strict';
  var STATE = 'flutter.cakir_state_v1';
  // ad, koyu vurgu, açık vurgu, koyu zemin, ikincil vurgu
  var SCHEMES = [
    ['Gece', '#5B8CFF', '#2563EB', '#060A16', '#2DD4BF'],
    ['Klasik', '#FFB547', '#F59E0B', '#090D16', '#FF7A59'],
    ['Okyanus', '#2DD4BF', '#0D9488', '#071318', '#60A5FA'],
    ['Orman', '#4ADE80', '#16A34A', '#08110B', '#A3E635'],
    ['Gül', '#F472B6', '#DB2777', '#140A10', '#A78BFA'],
    ['Mor', '#A78BFA', '#7C3AED', '#0A0A14', '#F472B6'],
  ];

  function rgb(h) { return [1, 3, 5].map(function (i) { return parseInt(h.substr(i, 2), 16); }); }
  function mix(a, b, t) {
    var x = rgb(a), y = rgb(b);
    return '#' + x.map(function (v, i) { return ('0' + Math.round(v + (y[i] - v) * t).toString(16)).slice(-2); }).join('').toUpperCase();
  }

  function build(dark, i) {
    var s = SCHEMES[Math.max(0, Math.min(SCHEMES.length - 1, i))];
    var acc = dark ? s[1] : s[2], bg = s[3];
    if (!dark) {
      return {
        bg: mix('#F4F5FA', acc, 0.03), surface: '#FFFFFF', card: '#FFFFFF', cardHi: mix('#F1F3F8', acc, 0.05),
        border: mix('#E3E7EF', acc, 0.08), text: '#0E1222', muted: '#636B82', faint: '#B2B9C8',
        accent: acc, accent2: mix(s[4], '#000000', 0.18), accentInk: '#FFFFFF',
        success: '#10B981', danger: '#E5484D', info: '#3B82F6', warn: '#EA7A12',
      };
    }
    function tint(t) { return mix(bg, acc, t); }
    return {
      bg: bg, surface: mix(tint(0.03), '#111729', 0.5), card: mix(tint(0.05), '#141B2E', 0.55),
      cardHi: mix(tint(0.08), '#1B2440', 0.55), border: mix(tint(0.13), '#232E4A', 0.55),
      text: '#F1F4FC', muted: '#93A0BD', faint: '#4D5878',
      accent: acc, accent2: s[4], accentInk: '#050B1C',
      success: '#34D399', danger: '#F87171', info: '#60A5FA', warn: '#FB923C',
    };
  }

  var night = window.matchMedia ? matchMedia('(prefers-color-scheme: dark)') : null;
  function read() {
    var mode = 0, cs = 0;
    try {
      var raw = localStorage.getItem(STATE);
      if (raw) {
        var v = JSON.parse(raw);
        if (typeof v === 'string') v = JSON.parse(v);
        var st = (v && v.settings) || {};
        mode = +st.themeMode || 0;
        cs = +st.cs || 0;
      }
    } catch (e) {}
    // 0 koyu, 1 açık, 2 cihazla aynı
    return { dark: mode === 0 || (mode === 2 && !!night && night.matches), cs: cs };
  }

  var last = '';
  function apply() {
    var t = read(), key = t.dark + '|' + t.cs;
    if (key === last) return;
    last = key;
    var p = build(t.dark, t.cs), el = document.documentElement;
    for (var k in p) {
      el.style.setProperty('--' + k, p[k]);
      el.style.setProperty('--' + k + '-c', rgb(p[k]).join(' '));
    }
    el.style.colorScheme = t.dark ? 'dark' : 'light';
    el.dataset.tema = t.dark ? 'koyu' : 'acik';
    var m = document.querySelector('meta[name=theme-color]');
    if (m) m.setAttribute('content', p.bg);
  }
  window.addEventListener('storage', function (e) { if (!e.key || e.key === STATE) apply(); });
  if (night && night.addEventListener) night.addEventListener('change', apply);
  window.CakirTema = { apply: apply };
  apply();
})();
