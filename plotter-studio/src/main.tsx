import React from 'react';
import { createRoot } from 'react-dom/client';
import App from './App';
import './styles.css';

createRoot(document.getElementById('root')!).render(<React.StrictMode><App /></React.StrictMode>);

// expose the store for debugging / automated tests
import { useStore } from './store';
(window as unknown as { __plotter: typeof useStore }).__plotter = useStore;

// offline support when served over http(s) (not from file://, not inside sandboxed frames)
if ('serviceWorker' in navigator && /^https?:$/.test(location.protocol) && !import.meta.env.DEV && window.self === window.top) {
  window.addEventListener('load', () => { navigator.serviceWorker.register('./sw.js').catch(() => {}); });
}
