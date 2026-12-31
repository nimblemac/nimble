import { startGlass } from './glass.js';

// The same glass N for the Mac app's window.
startGlass(document.querySelector('canvas'), {
  isCalm: matchMedia('(prefers-reduced-motion: reduce)').matches,
  isShining: location.hash === '#shine',
  place: () => ({ middle: 0.33, size: 0.36 }),
});
addEventListener('contextmenu', (event) => event.preventDefault());
