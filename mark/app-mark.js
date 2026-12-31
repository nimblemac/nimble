import { startMetal } from './metal.js';

// The same spinning N, on its own, for the Mac app's window.
startMetal(document.querySelector('#metal'), matchMedia('(prefers-reduced-motion: reduce)').matches);
