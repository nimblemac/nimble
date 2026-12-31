import { WebGLRenderer, Scene, PerspectiveCamera, Group, Mesh, MeshPhysicalMaterial, TubeGeometry, SphereGeometry, CurvePath, LineCurve3, QuadraticBezierCurve3, Vector3, PMREMGenerator, CanvasTexture, EquirectangularReflectionMapping, SRGBColorSpace, ACESFilmicToneMapping } from 'three';

export const CORNERS = [[-1.27, -1.2], [-0.67, 1], [0.4, -1.13], [0.93, 0.47]]; // the Nimble N
export const DOT = [1.32, 1.24];
export const THICKNESS = 0.27;
const BEND = 0.46;
const MAX_PIXEL_RATIO = 2;

const corner = (i) => new Vector3(CORNERS[i][0], CORNERS[i][1], 0);
const toward = (from, to, distance) => from.clone().add(to.clone().sub(from).setLength(distance));

export function strokeCurve() {
  const [a, b, c, d] = [0, 1, 2, 3].map(corner);
  const path = new CurvePath();
  const [b1, b2, c1, c2] = [toward(b, a, BEND), toward(b, c, BEND), toward(c, b, BEND), toward(c, d, BEND)];
  for (const part of [new LineCurve3(a, b1), new QuadraticBezierCurve3(b1, b, b2), new LineCurve3(b2, c1), new QuadraticBezierCurve3(c1, c, c2), new LineCurve3(c2, d)]) path.add(part);
  return path;
}

/** The room the metal reflects: bright sky, a dark horizon and a pale floor, plus long lamps. */
export function studio(renderer) {
  const wall = Object.assign(document.createElement('canvas'), { width: 1024, height: 512 });
  const paint = wall.getContext('2d');
  const sky = paint.createLinearGradient(0, 0, 0, 512);
  for (const [stop, color] of [[0, '#ffffff'], [0.26, '#f4faf8'], [0.42, '#9db5ae'], [0.495, '#3c5750'], [0.52, '#04110f'], [0.6, '#12352e'], [0.72, '#6f938a'], [0.86, '#dbe8e4'], [1, '#ffffff']]) sky.addColorStop(stop, color);
  paint.fillStyle = sky;
  paint.fillRect(0, 0, 1024, 512);
  paint.filter = 'blur(5px)';
  for (const [x, y, width, height, color] of [[70, 60, 60, 330, '#ffffff'], [330, 90, 26, 330, '#ffffff'], [560, 150, 120, 220, '#0b2c26'], [720, 40, 90, 300, '#ffffff'], [900, 170, 50, 190, '#0b2c26'], [460, 210, 34, 110, '#ff7a66']]) {
    paint.fillStyle = color;
    paint.fillRect(x, y, width, height);
  }
  const picture = new CanvasTexture(wall);
  picture.mapping = EquirectangularReflectionMapping;
  picture.colorSpace = SRGBColorSpace;
  const maker = new PMREMGenerator(renderer);
  const texture = maker.fromEquirectangular(picture).texture;
  picture.dispose();
  maker.dispose();
  return texture;
}

export function liquidMetal(time) {
  const metal = new MeshPhysicalMaterial({ color: 0xf4f8f7, metalness: 1, roughness: 0.05, envMapIntensity: 1.9 });
  metal.onBeforeCompile = (shader) => {
    Object.assign(shader.uniforms, time);
    shader.vertexShader = shader.vertexShader.replace('#include <common>', '#include <common>\nvarying vec3 vSpot;').replace('#include <begin_vertex>', '#include <begin_vertex>\nvSpot = position;');
    shader.fragmentShader = shader.fragmentShader.replace('#include <common>', '#include <common>\nvarying vec3 vSpot; uniform float uTime; uniform float uStir;')
      .replace('#include <normal_fragment_maps>', `#include <normal_fragment_maps>
        vec3 q = vSpot * 2.6 + vec3(0., uTime * .35, uTime * .2);
        vec3 flow = vec3(sin(q.y * 1.7 + sin(q.x * 2.1 + uTime * .4)), sin(q.x * 1.9 + sin(q.y * 1.6 - uTime * .3)), sin(q.x + q.y));
        normal = normalize(normal + flow * (.09 + uStir * .3));`);
  };
  return metal;
}

export function startMetal(canvas, isCalm) {
  const renderer = new WebGLRenderer({ canvas, alpha: true, antialias: true, powerPreference: 'high-performance' });
  renderer.toneMapping = ACESFilmicToneMapping;
  const scene = new Scene();
  const camera = new PerspectiveCamera(28, 1, 0.1, 50);
  scene.environment = studio(renderer);

  const uniforms = { uTime: { value: 0 }, uStir: { value: 0 } };
  const metal = liquidMetal(uniforms);
  const mark = new Group();
  mark.add(new Mesh(new TubeGeometry(strokeCurve(), 900, THICKNESS, 64), metal));
  for (const i of [0, 3]) { mark.add(new Mesh(new SphereGeometry(THICKNESS, 48, 32).translate(...corner(i).toArray()), metal)); }
  const dot = new Mesh(new SphereGeometry(0.29, 64, 48), new MeshPhysicalMaterial({ color: 0xff4a32, metalness: 0.35, roughness: 0.18, clearcoat: 1, envMapIntensity: 1.7 }));
  dot.position.set(DOT[0], DOT[1], 0);
  mark.add(dot);
  scene.add(mark);

  let spin = { x: 0, y: 0 };
  let turn = { x: 0, y: -0.35 };
  let look = { x: 0, y: 0 };
  let held = null;
  let isVisible = true;
  let frame = 0;
  let before = 0;

  const resize = () => {
    const { clientWidth: width, clientHeight: height } = canvas;
    if (!width || !height) return;
    renderer.setPixelRatio(Math.min(devicePixelRatio, MAX_PIXEL_RATIO));
    renderer.setSize(width, height, false);
    camera.aspect = width / height;
    camera.position.z = Math.max(8.1, 8.6 / camera.aspect);
    camera.updateProjectionMatrix();
    renderer.render(scene, camera);
  };
  const tick = (now) => {
    const step = Math.min((now - before) / 1000, 0.05);
    before = now;
    uniforms.uTime.value += step;
    uniforms.uStir.value *= 0.965;
    if (!held) {
      spin = { x: spin.x * 0.95, y: spin.y * 0.95 };
      const home = Math.round(turn.y / (Math.PI * 2)) * Math.PI * 2;
      const rest = { x: look.y * 0.22, y: home - 0.3 + look.x * 0.45 + Math.sin(now / 2600) * 0.12 };
      turn = { x: turn.x + spin.x + (rest.x - turn.x) * 0.035, y: turn.y + spin.y + (rest.y - turn.y) * 0.035 };
    }
    mark.rotation.set(turn.x, turn.y, 0);
    dot.position.y = DOT[1] + Math.sin(now / 900) * 0.045;
    renderer.render(scene, camera);
    frame = isVisible ? requestAnimationFrame(tick) : 0;
  };

  new ResizeObserver(resize).observe(canvas);
  resize();
  mark.rotation.y = turn.y;
  if (isCalm) { renderer.render(scene, camera); return; }
  addEventListener('pointermove', (event) => {
    look = { x: event.clientX / innerWidth - 0.5, y: event.clientY / innerHeight - 0.5 };
    if (!held) return;
    const move = { x: event.clientX - held.x, y: event.clientY - held.y };
    held = { x: event.clientX, y: event.clientY };
    spin = { x: move.y * 0.004, y: move.x * 0.006 };
    turn = { x: turn.x + spin.x, y: turn.y + spin.y };
    uniforms.uStir.value = Math.min(1, uniforms.uStir.value + Math.hypot(move.x, move.y) * 0.004);
  }, { passive: true });
  canvas.addEventListener('pointerdown', (event) => { held = { x: event.clientX, y: event.clientY }; uniforms.uStir.value = Math.min(1, uniforms.uStir.value + 0.35); });
  for (const name of ['pointerup', 'pointercancel']) addEventListener(name, () => { held = null; });
  new IntersectionObserver(([entry]) => {
    isVisible = entry.isIntersecting;
    if (isVisible && !frame) { before = performance.now(); frame = requestAnimationFrame(tick); }
  }).observe(canvas);
}
