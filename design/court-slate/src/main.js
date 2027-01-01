import {
  Box3, CanvasTexture, DirectionalLight, Euler, Group, HemisphereLight, MathUtils, Mesh, MeshBasicMaterial,
  PerspectiveCamera, PlaneGeometry, PMREMGenerator, Quaternion, Raycaster, Scene, ShadowMaterial, SRGBColorSpace, Vector2, Vector3,
  VSMShadowMap, WebGLRenderer,
} from "three";
import { GLTFLoader } from "three/addons/loaders/GLTFLoader.js";
import { RoomEnvironment } from "three/addons/environments/RoomEnvironment.js";
import { Slate, W, H } from "./screens.js";
import glb from "./slate.glb";

const calm = matchMedia("(prefers-reduced-motion: reduce)").matches;
const narrow = matchMedia("(max-width: 860px)");
const rad = MathUtils.degToRad;
const $ = (s) => document.querySelector(s);

const stage = $("#stage"), view = $("#view"), labelBox = $("#labels");
const chapters = [...document.querySelectorAll(".chapter")];

// Where each chapter turns the slate: pitch, yaw and roll in degrees.
// `fill` is how much of the free space it takes.
const POSES = {
  hero: { turn: [-36, 20, 12], fill: 1.04 },
  roll: { turn: [-14, 14, 0], fill: 1 },
  play: { turn: [-10, -12, 0], fill: 1.02 },
  drill: { turn: [-16, 16, 2], fill: 1 },
  board: { turn: [-20, -9, 0], fill: 1.02 },
  carry: { turn: [-16, 203, -5], fill: 1.04 },
  inside: { turn: [-62, 0, 34], fill: 1.08, open: 1, x0: 0.53, x1: 0.87 },
};
const SCREENS = { hero: "today", roll: "roll", play: "play", drill: "drill", board: "court", carry: "today", inside: "play" };

const LAYERS = {                         // how far each part lifts when it opens
  Front: 1.75, Panel: 1.05, Digitizer: 0.45, Back: -0.35,
  SpineCap: 1.75, Electronics: 1.0, Battery: 0.3, SpineBody: -0.6,
};
const LABELS = [
  ["Front", "Front frame", [1.61, -0.6, 0.06], 1], ["Panel", "E-ink panel", [1.55, -0.6, 0.05], 1],
  ["Digitizer", "Pen layer", [1.54, -0.6, 0.03], 1], ["Back", "Back shell", [1.61, -0.6, 0.02], 1],
  ["SpineCap", "Two keys", [-1.61, 0.3, 0.05], -1], ["Electronics", "Computer", [-1.57, 0.75, 0], -1],
  ["Battery", "Battery", [-1.57, 0.2, 0], -1], ["SpineBody", "Grip", [-1.61, -0.6, -0.05], -1],
];

const slate = new Slate({ calm });
let renderer;
try {
  renderer = new WebGLRenderer({ canvas: view, antialias: true, alpha: true });
} catch {
  document.documentElement.classList.add("flat");
}
if (renderer) start().catch((e) => { console.error(e); document.documentElement.classList.add("flat"); });

async function start() {
  await Promise.all([...document.fonts].filter((f) => f.family.includes("Slate")).map((f) => f.load()));
  slate.refresh(true);

  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = VSMShadowMap;
  renderer.shadowMap.autoUpdate = false;

  const scene = new Scene();
  const camera = new PerspectiveCamera(26, 1, 0.1, 60);
  camera.position.z = 11;
  const pm = new PMREMGenerator(renderer);
  scene.environment = pm.fromScene(new RoomEnvironment(), 0.05).texture;
  scene.environmentIntensity = 0.5;
  scene.add(new HemisphereLight(0xffffff, 0xb9bec6, 0.55));
  const sun = new DirectionalLight(0xffffff, 1.55);
  sun.position.set(-1.9, 4.2, 8.5);
  sun.castShadow = true;
  sun.shadow.mapSize.set(512, 512);
  sun.shadow.radius = 26; sun.shadow.blurSamples = 25; sun.shadow.bias = -0.002; sun.shadow.normalBias = 0.03;
  Object.assign(sun.shadow.camera, { left: -5, right: 5, top: 5, bottom: -5, near: 1, far: 20 });
  scene.add(sun);
  const wall = new Mesh(new PlaneGeometry(40, 40), new ShadowMaterial({ opacity: 0.13 }));
  wall.position.z = -1.9;
  wall.receiveShadow = true;
  scene.add(wall);

  // root: place and size on the page. tilt: the chapter's angle plus the
  // visitor's drag. spin: landscape or upright.
  const root = new Group(), tilt = new Group(), spin = new Group();
  scene.add(root); root.add(tilt); tilt.add(spin);
  const { scene: model } = await new GLTFLoader().parseAsync(glb.buffer.slice(glb.byteOffset, glb.byteOffset + glb.byteLength), "");
  spin.add(model);
  const part = Object.fromEntries([...Object.keys(LAYERS), "Pen", "Screen", "BtnNext", "BtnBack"].map((n) => [n, model.getObjectByName(n)]));
  const rest = Object.fromEntries(Object.keys(LAYERS).map((n) => [n, part[n].position.z]));
  const keyRest = part.BtnNext.position.z;

  const paper = new CanvasTexture(slate.out);
  paper.colorSpace = SRGBColorSpace;
  paper.flipY = false;
  paper.anisotropy = renderer.capabilities.getMaxAnisotropy();
  // Unlit: paper this matt looks the same from every side.
  part.Screen.material = new MeshBasicMaterial({ map: paper, color: 0xf1f2ee });
  model.traverse((o) => { if (o.isMesh) { o.castShadow = o.name !== "Screen"; o.receiveShadow = o !== part.Screen; } });
  model.traverse((o) => { if (o.material?.name === "SpineBlue") { o.material.envMapIntensity = 0.35; o.material.roughness = 0.7; o.material.color.setRGB(0.0075, 0.025, 0.155); } });

  const labels = LABELS.map(([group, name, at, side]) => {
    const el = document.createElement("span");
    el.className = `label ${side < 0 ? "left" : "right"}`;
    el.textContent = name;
    labelBox.append(el);
    return { el, side, group: part[group], at: new Vector3(...at) };
  });

  // ---------------------------------------------------------------- state

  let chapter = null, dirty = true, drag = 0, dragY = 0;
  const now = { q: new Quaternion(), spin: 0, open: 0, scale: 1, pos: new Vector3() };
  const goal = { q: new Quaternion(), spin: 0, open: 0, scale: 1, pos: new Vector3() };
  const penDock = { p: part.Pen.position.clone(), q: part.Pen.quaternion.clone() };
  const penHeld = new Quaternion().setFromUnitVectors(new Vector3(0, 1, 0), new Vector3(0.5, -0.62, 0.66).normalize());
  const penAt = penDock.p.clone();
  const pressed = { BtnNext: 0, BtnBack: 0 };
  let tip = null, writing = false;
  const wake = () => { dirty = true; };

  slate.onchange = () => { paper.needsUpdate = true; syncControls(); wake(); };
  slate.onscreen = () => { tip = null; aim(); };

  function region() {
    const w = stage.clientWidth, h = stage.clientHeight;
    return narrow.matches ? { x0: 0.04, x1: 0.96, y0: 0.1, y1: 0.95, w, h } : { x0: 0.41, x1: 0.975, y0: 0.11, y1: 0.93, w, h };
  }

  function resize() {
    const { w, h } = region();
    renderer.setPixelRatio(Math.min(devicePixelRatio, 2));
    renderer.setSize(w, h, false);
    camera.aspect = w / h;
    camera.updateProjectionMatrix();
    aim(true);
  }

  /** Work out where the slate should be: turn it, measure it, fit it. */
  function aim(jump = false) {
    const pose = POSES[chapter ?? "hero"], [x, y, z] = pose.turn.map(rad);
    goal.spin = slate.portrait ? -Math.PI / 2 : 0;
    goal.open = pose.open ?? 0;
    goal.q.setFromEuler(new Euler(x + dragY, y + drag, 0)).multiply(new Quaternion().setFromEuler(new Euler(0, 0, z)));

    const box = new Box3(), up = goal.open ? 1.85 : 0.07, down = goal.open ? -0.75 : -0.12;
    const turn = goal.q.clone().multiply(new Quaternion().setFromEuler(new Euler(0, 0, goal.spin)));
    for (const a of [-1.66, 1.61]) for (const b of [-1.11, 1.11]) for (const c of [down, up]) box.expandByPoint(new Vector3(a, b, c).applyQuaternion(turn));
    const size = box.getSize(new Vector3()), mid = box.getCenter(new Vector3());
    const r = { ...region(), ...(narrow.matches ? (pose.open && { x0: 0.25, x1: 0.8 }) : pose.x0 && { x0: pose.x0, x1: pose.x1 }) }, tall = 2 * camera.position.z * Math.tan(rad(camera.fov / 2)), wide = tall * (r.w / r.h);
    const s = 0.9 * pose.fill * Math.min(((r.x1 - r.x0) * wide) / size.x, ((r.y1 - r.y0) * tall) / size.y);
    goal.scale = s;
    goal.pos.set(((r.x0 + r.x1) / 2 - 0.5) * wide - mid.x * s, (0.5 - (r.y0 + r.y1) / 2) * tall - mid.y * s, 0);
    if (jump || calm) { now.q.copy(goal.q); now.spin = goal.spin; now.open = goal.open; now.scale = goal.scale; now.pos.copy(goal.pos); }
    wake();
  }

  // ---------------------------------------------------------------- loop

  let last = performance.now(), wasMoving = true;
  function frame(t) {
    requestAnimationFrame(frame);
    const dt = Math.min(0.12, (t - last) / 1000);
    last = t;
    for (let left = dt; demo && left > 0; left -= 0.016) demo(Math.min(left, 0.016));
    if (!dirty || stage.getBoundingClientRect().bottom < 0) return;
    dirty = false;
    const k = calm ? 1 : 1 - Math.exp(-dt * 5.2), quick = calm ? 1 : 1 - Math.exp(-dt * 16);
    now.q.slerp(goal.q, k);
    now.spin += (goal.spin - now.spin) * k;
    now.open += (goal.open - now.open) * k;
    now.scale += (goal.scale - now.scale) * k;
    now.pos.lerp(goal.pos, k);
    root.position.copy(now.pos); root.scale.setScalar(now.scale);
    tilt.quaternion.copy(now.q); spin.rotation.z = now.spin;
    for (const n in LAYERS) part[n].position.z = rest[n] + LAYERS[n] * now.open;
    for (const n in pressed) {
      pressed[n] = Math.max(0, pressed[n] - dt * 5);
      part[n].position.z = keyRest - 0.007 * Math.min(1, pressed[n] * 2);
      if (pressed[n]) wake();
    }

    // The pen leaves its dock for the pages you write on.
    const out = slate.inked && !goal.open;
    const spot = out ? (tip ?? new Vector3(1.02, -0.5, 0.3)) : penDock.p.clone().add(new Vector3(0, 0, LAYERS.SpineBody * now.open));
    penAt.lerp(spot, writing ? 1 : quick * (tip ? 1 : 0.35));
    part.Pen.position.copy(penAt);
    part.Pen.quaternion.slerp(out ? penHeld : penDock.q, calm ? 1 : k * 1.3);

    const moving = now.q.angleTo(goal.q) > 1e-3 || Math.abs(now.spin - goal.spin) > 1e-3 || Math.abs(now.open - goal.open) > 1e-3
      || Math.abs(now.scale - goal.scale) > 1e-3 || now.pos.distanceTo(goal.pos) > 1e-3 || penAt.distanceTo(spot) > 2e-3
      || part.Pen.quaternion.angleTo(out ? penHeld : penDock.q) > 1e-2;
    if (moving) wake();
    renderer.shadowMap.needsUpdate = moving || wasMoving;
    wasMoving = moving;
    renderer.render(scene, camera);
    placeLabels();
  }

  const v = new Vector3();
  function placeLabels() {
    const show = now.open > 0.85;
    labelBox.classList.toggle("on", show);
    if (!show) return;
    const { w, h } = region();
    for (const l of labels) {
      v.copy(l.at); l.group.localToWorld(v); v.project(camera);
      l.el.style.transform = `translate(${((v.x + 1) / 2) * w}px, ${((1 - v.y) / 2) * h}px)`;
    }
  }

  // ---------------------------------------------------------------- hands

  const ray = new Raycaster(), ndc = new Vector2();
  function under(e) {
    const b = view.getBoundingClientRect();
    ndc.set(((e.clientX - b.left) / b.width) * 2 - 1, 1 - ((e.clientY - b.top) / b.height) * 2);
    ray.setFromCamera(ndc, camera);
    const h = ray.intersectObject(model, true).find((i) => !i.object.name.startsWith("Pen"));
    if (!h) return null;
    if (h.object === part.Screen && !goal.open) return { screen: [h.uv.x * W, h.uv.y * H], at: model.worldToLocal(h.point.clone()) };
    for (const n of ["BtnNext", "BtnBack"]) if (h.object === part[n] || h.object.parent === part[n]) return { key: n };
    return { body: true };
  }

  let down = null, hold = 0;
  const penTo = (at, lift) => { tip = at.clone(); tip.z = 0.056 + lift; };

  // A finger that lands on a page you can write on draws; anywhere else the
  // page still scrolls.
  view.addEventListener("touchstart", (e) => {
    const u = e.touches.length === 1 && under(e.touches[0]);
    if (u?.screen && slate.inked && u.screen[0] > 206) e.preventDefault();
  }, { passive: false });

  view.addEventListener("pointerdown", (e) => {
    if (e.button) return;
    demo = null;
    const u = under(e);
    down = { x: e.clientX, y: e.clientY, u, turned: drag, tipped: dragY, moved: false };
    if (u?.screen && slate.penDown(...u.screen)) {
      view.setPointerCapture(e.pointerId);
      writing = true; penTo(u.at, 0); wake();
      return;
    }
    if (u?.screen && slate.screen === "roll") hold = setTimeout(() => { if (down && !down.moved) { slate.tap(...down.u.screen, true); down.u = null; } }, 480);
  });

  view.addEventListener("pointermove", (e) => {
    if (writing) {
      for (const p of e.getCoalescedEvents?.() ?? [e]) { const u = under(p); if (u?.screen) { slate.penMove(...u.screen); penTo(u.at, 0); } }
      wake();
      return;
    }
    if (down) {
      const dx = e.clientX - down.x, dy = e.clientY - down.y;
      if (!down.moved && Math.hypot(dx, dy) < 7) return;
      if (!down.moved) { down.moved = true; clearTimeout(hold); view.setPointerCapture(e.pointerId); }
      drag = down.turned + dx * 0.0062;
      if (e.pointerType === "mouse") dragY = MathUtils.clamp(down.tipped + dy * 0.004, -0.7, 0.7);
      aim();
      return;
    }
    const u = under(e);
    const live = u?.key || (u?.screen && slate.hit(...u.screen));
    view.style.cursor = live ? "pointer" : u?.screen && slate.inked ? "crosshair" : u ? "grab" : "";
    if (u?.screen && slate.inked && !live && !demo) { penTo(u.at, 0.07); wake(); }
  });

  const up = () => {
    clearTimeout(hold);
    if (writing) { writing = false; slate.penUp(); if (tip) tip.z += 0.07; wake(); down = null; return; }
    if (down && !down.moved && down.u) {
      if (down.u.key) press(down.u.key);
      else if (down.u.screen) slate.tap(...down.u.screen);
    }
    down = null;
  };
  view.addEventListener("pointerup", up);
  view.addEventListener("pointercancel", () => { clearTimeout(hold); if (writing) { writing = false; slate.penUp(); } down = null; });

  function press(n) { pressed[n] = 1; wake(); n === "BtnNext" ? slate.next() : slate.back(); }

  // ---------------------------------------------------------------- chapters

  let demo = null, timer = 0, marked = false, drawn = false;

  function enter(name) {
    if (name === chapter) return;
    chapter = name;
    drag = dragY = 0; demo = null; clearTimeout(timer);
    if (name === "play") slate.step = calm ? 1 : 0;
    if (name === "inside") slate.step = 1;
    slate.stop();
    slate.go(SCREENS[name]);
    aim();
    if (calm) return;
    if (name === "roll" && !marked) {
      marked = true;
      let i = 0;
      timer = setTimeout(function next() {
        if (slate.screen !== "roll" || down || i > 4) return;
        if (!slate.marks[i]) { slate.marks[i] = 1; slate.refresh(); }
        i++; timer = setTimeout(next, 420);
      }, 1100);
    }
    if (name === "play") timer = setTimeout(() => { if (slate.screen === "play" && !slate.playing) slate.play(); }, 1500);
    if (name === "board" && !drawn) timer = setTimeout(() => { if (slate.screen === "court" && !writing) { drawn = true; demo = sketch(); } }, 1200);
  }

  /** The pen draws a give and go, until someone takes it. */
  function sketch() {
    const P = (x, y) => { const [a, b] = slate.pt({ x, y }); return [a, b]; };
    const lines = [
      [P(7.0, 8.6), P(5.7, 6.6)],
      [P(8.1, 9.0), P(9.6, 7.2), P(8.9, 4.6), P(7.9, 2.5)],
    ];
    let line = 0, f = 0, wait = 0;
    const at = (pts, t) => {
      const n = pts.length - 1, i = Math.min(n - 1, Math.floor(t * n)), u = t * n - i, p = [pts[i - 1] ?? pts[i], pts[i], pts[i + 1], pts[i + 2] ?? pts[i + 1]];
      return [0, 1].map((a) => 0.5 * (2 * p[1][a] + (p[2][a] - p[0][a]) * u + (2 * p[0][a] - 5 * p[1][a] + 4 * p[2][a] - p[3][a]) * u * u + (3 * p[1][a] - p[0][a] - 3 * p[2][a] + p[3][a]) * u ** 3));
    };
    const place = ([x, y], lift) => penTo(new Vector3(screenX(x), screenY(y), 0), lift);
    return (dt) => {
      wake();
      if (slate.screen !== "court") { slate.penUp(); writing = false; demo = null; return; }
      if (wait > 0) { wait -= dt; place(at(lines[line], 0), 0.09); return; }
      if (f === 0) { slate.stroke = [at(lines[line], 0)]; slate.strokes.court.push(slate.stroke); writing = true; }
      f = Math.min(1, f + dt / (0.5 + 0.35 * lines[line].length));
      const p = at(lines[line], f);
      slate.penMove(...p); place(p, 0);
      if (f === 1) {
        slate.penUp(); writing = false; f = 0; wait = 0.5; line++;
        if (line === lines.length) { tip.z += 0.1; tip.x += 0.12; demo = null; }
      }
    };
  }
  const sb = new Box3().setFromBufferAttribute(part.Screen.geometry.attributes.position);
  const screenX = (x) => sb.min.x + (x / W) * (sb.max.x - sb.min.x), screenY = (y) => sb.max.y - (y / H) * (sb.max.y - sb.min.y);

  function scrolled() {
    const line = innerHeight * (narrow.matches ? 0.78 : 0.5);
    const c = chapters.find((el) => el.getBoundingClientRect().bottom > line) ?? chapters[chapters.length - 1];
    enter(c.dataset.pose);
  }

  // ---------------------------------------------------------------- the page's own buttons

  function syncControls() {
    for (const b of document.querySelectorAll("[data-screen]")) b.setAttribute("aria-pressed", String(b.dataset.screen === slate.screen));
    $("#play").textContent = slate.playing ? "Stop" : "Play it again";
    $("#count").textContent = `${slate.present} of 12 present`;
  }
  const doing = {
    play: () => { slate.go("play"); slate.play(); },
    all: () => { clearTimeout(timer); slate.go("roll"); slate.marks = slate.marks.map((m) => m || 1); slate.refresh(true); },
    none: () => { clearTimeout(timer); slate.go("roll"); slate.marks.fill(0); slate.refresh(true); },
    wipe: () => { demo = null; slate.go("court"); slate.strokes.court = []; slate.refresh(true); },
  };
  for (const b of document.querySelectorAll("[data-do]")) b.addEventListener("click", () => doing[b.dataset.do]());
  for (const b of document.querySelectorAll("[data-screen]")) b.addEventListener("click", () => slate.go(b.dataset.screen));

  addEventListener("scroll", scrolled, { passive: true });
  new ResizeObserver(resize).observe(stage);
  resize();
  scrolled();
  aim(true);
  syncControls();
  document.documentElement.classList.add("ready");
  requestAnimationFrame(frame);

  // For the tests: where a panel pixel or a key is on the page right now.
  window.courtSlate = {
    slate,
    settled: () => !dirty && !demo,
    at(x, y) { part.Screen.updateWorldMatrix(true, false); return toPage(part.Screen.localToWorld(new Vector3(screenX(x), screenY(y), sb.max.z))); },
    key(n) { return toPage(new Box3().setFromObject(part[n]).getCenter(new Vector3())); },
  };
  function toPage(p) {
    p.project(camera);
    const b = view.getBoundingClientRect();
    return { x: b.left + ((p.x + 1) / 2) * b.width, y: b.top + ((1 - p.y) / 2) * b.height };
  }
}
