import { WebGLRenderer, Scene, PerspectiveCamera, Group, Mesh, MeshPhysicalMaterial, TubeGeometry, SphereGeometry, CurvePath, LineCurve3, QuadraticBezierCurve3, Vector3, Color, PMREMGenerator, CanvasTexture, EquirectangularReflectionMapping, SRGBColorSpace, NeutralToneMapping } from 'three';

// The Nimble N in green glass, in front of a soft green glow. The front page and the Mac app show the same one.
const CORNERS = [[-1.27, -1.2], [-0.67, 1], [0.4, -1.13], [0.93, 0.47]];
const DOT = [1.32, 1.24];
const THICKNESS = 0.27;
const BEND = 0.46;
const FIELD_OF_VIEW = 26;
const SHARPEST = 2;
const SHARPEST_ON_PHONE = 1.5;
const SOFTEST = 0.8;
const SLOW_FRAME = 1 / 40; // Seconds. Slower than this on average, and the picture gets a little softer.
const FRAMES_PER_CHECK = 40;
const SHINE_TIME = 1600;
// The light version, for the website: the page has to scroll smoothly next to it.
const LIGHT = { sharpness: 1.25, detail: 0.5, frameGap: 1000 / 31, seeThrough: 0.5, scrollRest: 140 };

const corner = (i) => new Vector3(...CORNERS[i], 0);
const toward = (from, to, distance) => from.clone().add(to.clone().sub(from).setLength(distance));

function strokeCurve() {
  const [a, b, c, d] = [0, 1, 2, 3].map(corner);
  const [b1, b2, c1, c2] = [toward(b, a, BEND), toward(b, c, BEND), toward(c, b, BEND), toward(c, d, BEND)];
  const path = new CurvePath();
  for (const part of [new LineCurve3(a, b1), new QuadraticBezierCurve3(b1, b, b2), new LineCurve3(b2, c1), new QuadraticBezierCurve3(c1, c, c2), new LineCurve3(c2, d)]) path.add(part);
  return path;
}

function painted(width, height, paint) {
  const canvas = Object.assign(document.createElement('canvas'), { width, height });
  paint(canvas.getContext('2d'), width, height);
  const picture = new CanvasTexture(canvas);
  picture.colorSpace = SRGBColorSpace;
  return picture;
}

/** What the glass reflects: a bright room with long lamps and green walls. */
export function studio(renderer) {
  const room = painted(1024, 512, (paint) => {
    const walls = paint.createLinearGradient(0, 0, 0, 512);
    for (const [stop, color] of [[0, '#ffffff'], [0.3, '#e9f7f1'], [0.48, '#8fc9b5'], [0.56, '#1f6b58'], [0.7, '#7fbfaa'], [1, '#f4fbf8']]) walls.addColorStop(stop, color);
    paint.fillStyle = walls;
    paint.fillRect(0, 0, 1024, 512);
    paint.filter = 'blur(6px)';
    for (const [x, y, w, h, color] of [[70, 40, 70, 350, '#ffffff'], [330, 70, 30, 340, '#ffffff'], [560, 130, 110, 240, '#124a3c'], [720, 30, 100, 320, '#ffffff'], [900, 150, 46, 210, '#124a3c']]) {
      paint.fillStyle = color;
      paint.fillRect(x, y, w, h);
    }
  });
  room.mapping = EquirectangularReflectionMapping;
  const maker = new PMREMGenerator(renderer);
  const { texture } = maker.fromEquirectangular(room);
  room.dispose();
  maker.dispose();
  return texture;
}

/** White at every edge, so the picture melts into the page. `center` is where the N sits, from 0 at the top to 1. */
function glow(center, across = 1024) {
  return painted(across, across, (paint, size) => {
    paint.fillStyle = '#ffffff';
    paint.fillRect(0, 0, size, size);
    for (const [x, y, reach, color] of [[0.5, center, 0.5, '104,204,172'], [0.42, center - 0.05, 0.34, '150,240,208'], [0.58, center + 0.04, 0.34, '70,196,158'], [0.5, center, 0.2, '64,214,166']]) {
      const light = paint.createRadialGradient(x * size, y * size, 0, x * size, y * size, reach * size);
      for (const [stop, strength] of [[0, 0.42], [0.2, 0.37], [0.4, 0.25], [0.6, 0.13], [0.8, 0.04], [1, 0]]) light.addColorStop(stop, `rgba(${color},${strength})`);
      paint.fillStyle = light;
      paint.fillRect(0, 0, size, size);
    }
    // A little grain, or the soft light shows as rings.
    const dots = paint.getImageData(0, 0, size, size);
    for (let i = 0; i < dots.data.length; i += 4) {
      if (dots.data[i] === 255) continue; // Pure white stays white, so the edges still melt into the page.
      const grain = (Math.random() - 0.5) * 3; for (let c = 0; c < 3; c += 1) dots.data[i + c] += grain;
    }
    paint.putImageData(dots, 0, 0);
    const fade = paint.createLinearGradient(0, 0.72 * size, 0, size);
    fade.addColorStop(0, 'rgba(255,255,255,0)');
    fade.addColorStop(1, 'rgba(255,255,255,1)');
    paint.fillStyle = fade;
    paint.fillRect(0, 0, size, size);
  });
}

export function buildMark(detail) {
  const glass = new MeshPhysicalMaterial({
    color: 0xffffff, roughness: 0, metalness: 0, transmission: 1, thickness: 0.7, ior: 1.24, dispersion: 1.5,
    attenuationColor: new Color(0x8fe3c8), attenuationDistance: 5, clearcoat: 1, clearcoatRoughness: 0.02, envMapIntensity: 0.32, specularIntensity: 0.7,
  });
  // Clear glass has hardly any colour of its own. The green light behind it comes through, gathers along the edges
  // and glows on the side facing away from the lamps, which mirror as sharp white streaks.
  glass.onBeforeCompile = (shader) => {
    shader.fragmentShader = shader.fragmentShader.replace('#include <opaque_fragment>', `
      vec3 side = normalize(normal);
      float facing = clamp(dot(side, normalize(vViewPosition)), 0., 1.);
      float upright = dot(side, normalize(vec3(-.55, .3, .78)));
      float slanted = dot(side, normalize(vec3(.42, .62, .66)));
      float wall = smoothstep(.62, .3, facing) * smoothstep(.02, .24, facing);
      outgoingLight = mix(outgoingLight, vec3(.05, .42, .31), wall * .62);
      float lit = max(smoothstep(.5, .95, dot(side, normalize(vec3(.62, -.5, .6)))), .7 * smoothstep(.55, .95, dot(side, normalize(vec3(-.5, -.62, .6)))));
      outgoingLight = mix(outgoingLight, vec3(.8, 1., .93), lit * .72);
      float streak = max(smoothstep(.95, .966, upright), smoothstep(.955, .97, slanted));
      float thin = max(smoothstep(.02, .008, abs(upright - .87)), smoothstep(.02, .008, abs(slanted - .88)));
      outgoingLight = mix(outgoingLight, vec3(1.), clamp(streak * .95 + thin * .22, 0., 1.));
      outgoingLight = mix(outgoingLight, vec3(.9, 1., .97), smoothstep(.2, .04, facing) * .85);
      #include <opaque_fragment>`);
  };
  const mark = new Group();
  mark.add(new Mesh(new TubeGeometry(strokeCurve(), Math.round(520 * detail), THICKNESS, Math.round(56 * detail)), glass));
  for (const i of [0, 3]) mark.add(new Mesh(new SphereGeometry(THICKNESS, 48, 32).translate(...CORNERS[i], 0), glass));
  const dot = new Mesh(new SphereGeometry(0.29, 56, 40), new MeshPhysicalMaterial({ color: 0xff6a52, roughness: 0.28, clearcoat: 1, clearcoatRoughness: 0.06, envMapIntensity: 1, emissive: 0xff5236, emissiveIntensity: 0.5 }));
  dot.position.set(...DOT, 0);
  mark.add(dot);
  return { mark, dot };
}

/**
 * Draws the N and keeps it turning slowly while it is on screen.
 * `place()` says where it goes: the middle, from 0 at the top to 1, and its height as a part of the canvas.
 */
export function startGlass(canvas, { isCalm, place, isShining = false, isLight = false }) {
  const isPhone = matchMedia('(pointer: coarse)').matches;
  let sharpness = isLight ? Math.min(devicePixelRatio, LIGHT.sharpness) : isPhone ? Math.min(devicePixelRatio, SHARPEST_ON_PHONE) : SHARPEST; // Drawn larger than needed on older screens, so edges stay clean.
  const renderer = new WebGLRenderer({ canvas, antialias: true, powerPreference: 'high-performance' });
  renderer.toneMapping = NeutralToneMapping;
  renderer.setClearColor(0xffffff);
  if (isLight) renderer.transmissionResolutionScale = LIGHT.seeThrough;
  const scene = new Scene();
  const camera = new PerspectiveCamera(FIELD_OF_VIEW, 1, 0.1, 60);
  scene.environment = studio(renderer);
  const { mark, dot } = buildMark(isLight ? LIGHT.detail : isPhone ? 0.6 : 1);
  scene.add(mark);

  let [look, eased] = [{ x: 0, y: 0 }, { x: 0, y: 0 }];
  let [isVisible, frame, before] = [true, 0, 0];
  let pace = { frames: 0, seconds: 0 };
  let shown = '';
  let begun = 0;
  let litAt = null;
  let lastScroll = -Infinity;

  const pose = (now) => {
    // Starts in the same pose as the still picture, so nobody sees the change.
    const time = now - begun;
    mark.rotation.set(0.06 + eased.y * 0.22, -0.34 + eased.x * 0.5 + Math.sin(time / 2800) * 0.16, 0);
    dot.position.y = DOT[1] + Math.sin(time / 1100) * 0.035;
    // Lights up and settles again.
    const shine = isShining && begun ? Math.sin(Math.PI * Math.min(1, time / SHINE_TIME)) : 0;
    renderer.toneMappingExposure = 1 + shine * 0.7;
    mark.scale.setScalar(1 + shine * 0.07);
    renderer.render(scene, camera);
  };
  const fit = () => {
    const { clientWidth: width, clientHeight: height } = canvas;
    if (!width || !height) return;
    const { middle, size } = place();
    const next = [width, height, middle, size, sharpness].join();
    if (next === shown) return;
    shown = next;
    renderer.setPixelRatio(sharpness);
    renderer.setSize(width, height, false);
    camera.aspect = width / height;
    const tall = 3.1 / size; // The N is about 3.1 high.
    camera.position.z = tall / 2 / Math.tan((FIELD_OF_VIEW * Math.PI) / 360);
    camera.setViewOffset(width, height, 0, (0.5 - middle) * height, width, height); // Moves the picture without tilting the N.
    camera.updateProjectionMatrix();
    if (litAt !== middle) {
      scene.background?.dispose();
      scene.background = glow(middle, isLight ? 512 : 1024);
      litAt = middle;
    }
    pose(before);
  };
  /** A slow computer gets a slightly softer picture instead of a jerky one. */
  const keepPace = (seconds) => {
    pace = { frames: pace.frames + 1, seconds: pace.seconds + seconds };
    if (pace.frames < FRAMES_PER_CHECK) return;
    const isSlow = pace.seconds / pace.frames > SLOW_FRAME;
    pace = { frames: 0, seconds: 0 };
    if (!isSlow || sharpness <= SOFTEST) return;
    sharpness = Math.max(SOFTEST, sharpness * 0.8);
    fit();
  };
  const tick = (now) => {
    // Fewer pictures a second, and none while the page moves. Nobody sees it on something this slow.
    if (isLight && (now - before < LIGHT.frameGap || now - lastScroll < LIGHT.scrollRest)) {
      frame = isVisible ? requestAnimationFrame(tick) : 0;
      return;
    }
    const gap = (now - before) / 1000;
    before = now;
    if (!isLight && gap < 0.25) keepPace(gap);
    eased = { x: eased.x + (look.x - eased.x) * 0.045, y: eased.y + (look.y - eased.y) * 0.045 };
    pose(now);
    frame = isVisible ? requestAnimationFrame(tick) : 0;
  };

  new ResizeObserver(fit).observe(canvas);
  fit();
  canvas.classList.add('ready');
  if (isCalm) return;
  begun = performance.now();
  before = begun;
  if (!isPhone) addEventListener('pointermove', (event) => { look = { x: event.clientX / innerWidth - 0.5, y: event.clientY / innerHeight - 0.5 }; }, { passive: true });
  if (isLight) addEventListener('scroll', () => { lastScroll = performance.now(); }, { passive: true });
  const watch = () => { if (isVisible && !document.hidden && !frame) { before = performance.now(); frame = requestAnimationFrame(tick); } };
  document.addEventListener('visibilitychange', watch);
  new IntersectionObserver(([entry]) => { isVisible = entry.isIntersecting; watch(); }).observe(canvas);
}
