import { WebGLRenderer, Scene, PerspectiveCamera, NeutralToneMapping } from 'three';
import { buildMark, studio } from './glass.js';

// Makes site/media/n.webp, the still N that shows before the moving one.
const SIZE = 900;
const TALL = 3.1 * 1.16;
const FIELD_OF_VIEW = 26;

function shoot(background) {
  const canvas = Object.assign(document.createElement('canvas'), { width: SIZE * 2, height: SIZE * 2 });
  const renderer = new WebGLRenderer({ canvas, antialias: true, preserveDrawingBuffer: true });
  renderer.setClearColor(background);
  renderer.toneMapping = NeutralToneMapping;
  const scene = new Scene();
  scene.environment = studio(renderer);
  const { mark } = buildMark(1);
  mark.rotation.set(0.06, -0.34, 0);
  scene.add(mark);
  const camera = new PerspectiveCamera(FIELD_OF_VIEW, 1, 0.1, 60);
  camera.position.z = TALL / 2 / Math.tan((FIELD_OF_VIEW * Math.PI) / 360);
  renderer.render(scene, camera);
  const flat = Object.assign(document.createElement('canvas'), { width: SIZE, height: SIZE });
  const paint = flat.getContext('2d');
  paint.imageSmoothingQuality = 'high';
  paint.drawImage(canvas, 0, 0, SIZE, SIZE);
  return paint.getImageData(0, 0, SIZE, SIZE);
}

/** What changes between a white and a black background is see-through. The rest is the glass itself. */
window.makeStill = () => {
  const [onWhite, onBlack] = [shoot(0xffffff), shoot(0x000000)];
  const still = new ImageData(SIZE, SIZE);
  for (let i = 0; i < still.data.length; i += 4) {
    const through = Math.max(0, ...[0, 1, 2].map((c) => onWhite.data[i + c] - onBlack.data[i + c])) / 255;
    const solid = Math.max(0, 1 - through);
    for (const c of [0, 1, 2]) still.data[i + c] = solid ? Math.min(255, onBlack.data[i + c] / solid) : 0;
    still.data[i + 3] = solid * 255;
  }
  const canvas = Object.assign(document.createElement('canvas'), { width: SIZE, height: SIZE });
  canvas.getContext('2d').putImageData(still, 0, 0);
  return canvas.toDataURL('image/webp', 0.86);
};
