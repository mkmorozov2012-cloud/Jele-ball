import * as THREE from 'three';
import { RoomEnvironment } from 'three/addons/environments/RoomEnvironment.js';
import { QUALITY, CURB } from './config.js';
import { Input } from './core/input.js';
import { makeRng } from './core/rng.js';
import * as Save from './core/save.js';
import { setAnisotropy, loadPhotos } from './world/textures.js';
import { EffectComposer } from 'three/addons/postprocessing/EffectComposer.js';
import { RenderPass } from 'three/addons/postprocessing/RenderPass.js';
import { UnrealBloomPass } from 'three/addons/postprocessing/UnrealBloomPass.js';
import { OutputPass } from 'three/addons/postprocessing/OutputPass.js';
import { GTAOPass } from 'three/addons/postprocessing/GTAOPass.js';
import { ShaderPass } from 'three/addons/postprocessing/ShaderPass.js';
import { buildCity, districtAt, DISTRICT_NAMES } from './world/city.js';
import { Environment, WEATHER_NAMES } from './world/environment.js';
import { Player } from './player/player.js';
import { loadCharacter } from './player/character.js';
import { CameraRig } from './camera/cameraRig.js';
import { Vehicle, collideVehicles } from './vehicles/vehicle.js';
import { CAR_TYPES, loadCarModels } from './vehicles/carModels.js';
import { Pickups } from './gameplay/pickups.js';
import { addProps } from './world/props.js';
import { Hud } from './ui/hud.js';
import { Minimap, BigMap } from './ui/minimap.js';
import { route } from './gameplay/gps.js';
import { TrafficLights } from './world/trafficLights.js';
import { Traffic } from './ai/traffic.js';
import { Pedestrians } from './ai/pedestrians.js';
import { Police } from './ai/police.js';
import { Economy } from './gameplay/economy.js';
import { Missions } from './gameplay/missions.js';
import { ShopUI } from './ui/shop.js';
import { Audio } from './audio/audio.js';
import { Particles } from './fx/particles.js';
import { Combat } from './gameplay/weapons.js';
import { Bank } from './gameplay/bank.js';
import { Officers } from './ai/officers.js';

const SPAWN = new THREE.Vector3(10, CURB, 30);
const START_MONEY = 500;

// ---------- renderer / scene ----------
const canvas = document.getElementById('game');
const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, powerPreference: 'high-performance' });
renderer.toneMapping = THREE.ACESFilmicToneMapping;
renderer.toneMappingExposure = 0.85;
renderer.shadowMap.enabled = true;
renderer.shadowMap.type = THREE.PCFSoftShadowMap;
setAnisotropy(Math.min(8, renderer.capabilities.getMaxAnisotropy()));

const scene = new THREE.Scene();
const camera = new THREE.PerspectiveCamera(62, innerWidth / innerHeight, 0.2, 2600);
const pmrem = new THREE.PMREMGenerator(renderer);
scene.environment = pmrem.fromScene(new RoomEnvironment(), 0.04).texture;

await loadPhotos();
const city = buildCity(scene);
const env = new Environment(scene, city);
await Promise.all([env.loadHdris(renderer), addProps(scene, city.props, city.mats.night), loadCarModels(), loadCharacter()]);
const player = new Player(scene);
const rig = new CameraRig(camera);
const input = new Input(canvas);
const hud = new Hud();
const minimap = new Minimap(document.getElementById('minimap'), city.map);
const rng = makeRng(77);
const pickups = new Pickups(scene, city.pickupSpots, rng);

// ---------- vehicles ----------
const cars = [];
const STREET = ['vesta', 'vesta', 'orion', 'orion', 'taxi', 'taiga', 'gruz', 'volna', 'bizon', 'strela', 'patrol'];
const RICH = ['strela', 'komet', 'taiga', 'bizon', 'orion'];
function spawnCar(type, x, z, h, color) {
  const c = new Vehicle(scene, type, color || rng.pick(CAR_TYPES[type].colors), x, z, h);
  cars.push(c);
  return c;
}
spawnCar('orion', 5.6, 40, Math.PI, '#2e4a62');
spawnCar('strela', 5.6, 52, Math.PI, '#d35400');
spawnCar('komet', 5.6, 64, Math.PI, '#8e44ad');
for (const s of city.carSpots) {
  if (cars.some((c) => Math.hypot(c.pos.x - s.x, c.pos.z - s.z) < 7)) continue;
  spawnCar(rng.pick(s.rich ? RICH : STREET), s.x, s.z, s.h);
}
function removeCar(c) {
  const i = cars.indexOf(c);
  if (i < 0 || c === player.vehicle) return;
  cars.splice(i, 1);
  scene.remove(c.mesh);
  c.lights.head.dispose?.(); c.lights.tail.dispose?.();
}
const lights = new TrafficLights(scene, city.col);
const traffic = new Traffic({ cars, lights, rng, spawn: (t, x, z, h) => spawnCar(t, x, z, h), remove: removeCar });
const police = new Police({ cars, col: city.col, rng, spawn: (t, x, z, h) => spawnCar(t, x, z, h), remove: removeCar, hud });
const peds = new Pedestrians(scene, rng, (ped) => police.crime('ped', 1, ped));
peds.benches = city.props.bench; peds.lights = lights;
const shop = new ShopUI();
const bigmap = new BigMap(document.getElementById('bigmap'), minimap, (p) => { state.waypoint = p; gps.timer = 0; });
const gps = { timer: 0, line: null };
const audio = new Audio();
const fx = new Particles(scene);
const flash = new THREE.PointLight(0xffa040, 0, 40, 1.5); scene.add(flash);
const burnt = new THREE.MeshStandardMaterial({ color: '#141210', roughness: 0.95 });

// Damaged engines smoke, dead ones burn and then explode.
function carEffects(dt) {
  for (const c of cars) {
    if (c.drowned) continue; // flooded engine: no fire under water
    if (c.wrecked) { if (Math.random() < dt * 3) fx.emit(c.pos.x, c.pos.y + 1, c.pos.z, 'black'); continue; }
    if (c.health >= 50 || c.pos.distanceToSquared(camera.position) > 150 * 150) continue;
    const f = c.forward, hx = c.pos.x + f.x * c.spec.L * 0.35, hz = c.pos.z + f.y * c.spec.L * 0.35, hy = c.pos.y + c.spec.H * 0.75;
    if (c.health > 0) { if (Math.random() < dt * 12) fx.emit(hx, hy, hz, c.health < 25 ? 'black' : 'smoke'); continue; }
    if (c.ai) { c.ai = null; c.driver = null; }
    c.fireT = (c.fireT ?? 8) - dt;
    fx.emit(hx, hy, hz, 'fire', 2); if (Math.random() < dt * 10) fx.emit(hx, hy + 0.5, hz, 'black');
    if (c.fireT <= 0) explode(c);
  }
}

function explode(c) {
  c.wrecked = true; c.siren = false;
  c.mesh.traverse((m) => { if (m.isMesh && m.material.name === 'Paint') m.material = burnt; });
  c.setLights(false, false, 0);
  c.vel.set(c.vel.x + (Math.random() - 0.5) * 4, c.vel.y + (Math.random() - 0.5) * 4);
  fx.emit(c.pos.x, c.pos.y + 1, c.pos.z, 'fire', 40); fx.emit(c.pos.x, c.pos.y + 1, c.pos.z, 'spark', 40); fx.emit(c.pos.x, c.pos.y + 1.5, c.pos.z, 'black', 30);
  flash.position.set(c.pos.x, c.pos.y + 2, c.pos.z); flash.intensity = 400;
  audio.impact(40); audio.boom?.();
  if (player.vehicle === c) { dropCar(c); hurt(150); }
  const d = Math.hypot(player.pos.x - c.pos.x, player.pos.z - c.pos.z);
  if (d < 8) { hurt(90 * (1 - d / 8)); player.vel.set((player.pos.x - c.pos.x) / (d + 0.1) * 8, 5, (player.pos.z - c.pos.z) / (d + 0.1) * 8); player.grounded = false; }
  for (const o of cars) {
    if (o === c) continue;
    const od = Math.hypot(o.pos.x - c.pos.x, o.pos.z - c.pos.z);
    if (od < 8) { o.health = Math.max(0, o.health - 40 * (1 - od / 8)); o.vel.x += (o.pos.x - c.pos.x) / od * 4; o.vel.y += (o.pos.z - c.pos.z) / od * 4; }
  }
}
const money = { get: () => state.money, add: (n) => { state.money = Math.max(0, state.money + n); if (n > 0) audio.cash(); } };
const gameCtx = { scene, player, cars, spawnCar: (t, x, z, h, c) => spawnCar(t, x, z, h, c), removeCar, dropCar: (c) => dropCar(c), hud, shop, env, money, police, peds, col: city.col, save: () => saveGame(), audio };
const headlight = new THREE.SpotLight(0xfff1d6, 0, 70, 0.5, 0.45, 1.2);
scene.add(headlight, headlight.target);

// ---------- game state ----------
const state = { mode: 'menu', money: START_MONEY, time: 0, deadTimer: 0, lastHurt: 99, settings: Save.readSettings() };
const economy = new Economy(gameCtx);
const officers = new Officers(scene, rng);
const combat = new Combat({ ...gameCtx, camera, rig, input, cars, col: city.col, fx, flash, officers });
const bank = new Bank({ ...gameCtx, combat, officers, rng }, city.map.bank);
const missions = new Missions(gameCtx);
window.__game = { bank, combat, officers, player, cars, rig, env, state, input, col: city.col, bigmap, traffic, peds, police, lights, economy, missions, shop, audio, renderer, scene, enterCar: (c) => enterCar(c), exitCar: () => exitCar() }; // debugging handle

function applyQuality() {
  const q = QUALITY[state.settings.quality];
  renderer.setPixelRatio(Math.min(2, devicePixelRatio * q.pixelRatio));
  renderer.setSize(innerWidth, innerHeight);
  const wasOn = renderer.shadowMap.enabled;
  renderer.shadowMap.enabled = q.shadows;
  env.sun.shadow.mapSize.set(q.shadowMap, q.shadowMap);
  env.sun.shadow.map?.dispose(); env.sun.shadow.map = null;
  if (wasOn !== q.shadows) scene.traverse((o) => { if (o.material) [].concat(o.material).forEach((m) => (m.needsUpdate = true)); });
  hud.setQuality(state.settings.quality);
  resize();
}
// Bloom on medium/high: glowing windows, lamps and headlights at night.
// HDR target with 4x MSAA so post-processing keeps antialiasing.
const composer = new EffectComposer(renderer, new THREE.WebGLRenderTarget(innerWidth, innerHeight, { type: THREE.HalfFloatType, samples: 4 }));
composer.addPass(new RenderPass(scene, camera));
const gtao = new GTAOPass(scene, camera, innerWidth, innerHeight); // ambient occlusion, high quality only
gtao.blendIntensity = 0.85;
gtao.updateGtaoMaterial({ radius: 0.6, distanceExponent: 1.5, thickness: 1.5, scale: 1 });
composer.addPass(gtao);
{ // alpha-tested impostors (userData.noAO) would enter GTAO's normal pass as solid quads: hide them there
  const hide = gtao._overrideVisibility.bind(gtao);
  gtao._overrideVisibility = () => { hide(); scene.traverse((o) => { if (o.userData.noAO && o.visible) { o.visible = false; gtao._visibilityCache.push(o); } }); };
}
const bloom = new UnrealBloomPass(new THREE.Vector2(innerWidth, innerHeight), 0.3, 0.5, 0.85);
composer.addPass(bloom);
composer.addPass(new OutputPass());
// Film grade: gentle contrast/saturation, warm highlights, vignette.
const grade = new ShaderPass({
  uniforms: { tDiffuse: { value: null }, night: { value: 0 } },
  vertexShader: 'varying vec2 vUv; void main(){ vUv = uv; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }',
  fragmentShader: `uniform sampler2D tDiffuse; uniform float night; varying vec2 vUv;
    void main(){
      vec3 c = texture2D(tDiffuse, vUv).rgb;
      float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
      c = mix(vec3(l), c, 1.08 - night * 0.1);                       // saturation
      c = (c - 0.5) * 1.06 + 0.5;                                      // contrast
      c *= mix(vec3(1.03, 1.0, 0.96), vec3(0.94, 0.98, 1.06), night);  // warm day, cool night
      vec2 d = vUv - 0.5; c *= 1.0 - dot(d, d) * 0.55;                 // vignette
      gl_FragColor = vec4(clamp(c, 0.0, 1.0), 1.0);
    }`,
});
composer.addPass(grade);
function resize() {
  camera.aspect = innerWidth / innerHeight; camera.updateProjectionMatrix();
  renderer.setSize(innerWidth, innerHeight);
  composer.setPixelRatio(renderer.getPixelRatio()); composer.setSize(innerWidth, innerHeight);
}
applyQuality();
resize();
addEventListener('resize', resize);

// ---------- enter / exit vehicles ----------
function nearestCar(maxGap = 2.2) {
  let best = null, bd = Infinity;
  for (const c of cars) {
    if (c.wrecked || c.driver === 'cop' || (c.ai && Math.abs(c.speed) > 3)) continue;
    for (const p of c.circles()) {
      const d = Math.hypot(p.x - player.pos.x, p.z - player.pos.z) - c.radius;
      if (d < maxGap && d < bd) { bd = d; best = c; }
    }
  }
  return best;
}

function enterCar(car) {
  if (car.driver === 'ai') { // carjacking: the driver is thrown out and runs
    car.ai = null;
    const e = car.exitPoint();
    peds.spawnFleeing(e.x, e.z, car.pos);
    police.crime('jack', 1, car.pos, true);
  } else if (car.driver) return;
  if (car.spec.police) police.crime('copcar', 2, car.pos);
  car.driver = 'player';
  player.vehicle = car;
  player.mesh.visible = false;
  audio.door();
  rig.yaw = car.heading; rig.pitch = Math.max(rig.pitch, 0.2);
  hud.toast(`${car.spec.police ? 'Вы угнали полицейскую машину' : 'Вы в машине'}: <b>${car.spec.name}</b>`, 2.5);
}

// Leave a car regardless of speed (scripted: garages, fence, missions).
function dropCar(car) {
  if (player.vehicle !== car) return;
  car.vel.set(0, 0);
  car.driver = null; player.vehicle = null;
  player.pos.copy(car.exitPoint());
  city.col.resolveCircle(player.pos, 0.4, 0);
  player.vel.set(0, 0, 0); player.facing = car.heading; player.mesh.visible = true;
  headlight.intensity = 0;
}

function exitCar() {
  const car = player.vehicle;
  if (!car) return;
  if (Math.abs(car.speed) > 8) { hud.toast('Слишком быстро, чтобы выйти', 1.5); return; }
  car.driver = null;
  player.vehicle = null;
  audio.door();
  const p = car.exitPoint();
  player.pos.copy(p);
  city.col.resolveCircle(player.pos, 0.4, 0);
  player.vel.set(0, 0, 0);
  player.facing = car.heading;
  player.mesh.visible = true;
  headlight.intensity = 0;
}

// ---------- save / load ----------
function snapshot() {
  const car = player.vehicle;
  return {
    money: state.money, health: player.health, time: env.time, weather: env.weather, camMode: rig.mode,
    pos: [player.pos.x, player.pos.y, player.pos.z], facing: player.facing,
    car: car && !car.owned ? { type: car.type, color: car.color, x: car.pos.x, z: car.pos.z, h: car.heading } : null,
    driving: car?.owned ? [car.pos.x, car.pos.z] : null,
    economy: economy.serialize(), missions: missions.serialize(), weapons: combat.serialize(), bank: bank.serialize(),
  };
}

function restore(s) {
  police.clear();
  if (player.vehicle) exitCar();
  if (player.vehicle) { player.vehicle.driver = null; player.vehicle = null; player.mesh.visible = true; }
  state.money = s.money ?? START_MONEY;
  player.health = s.health ?? 100;
  env.time = s.time ?? 10;
  if (s.weather) env.weather = s.weather;
  rig.mode = s.camMode || 'third';
  player.pos.fromArray(s.pos || SPAWN.toArray());
  player.facing = s.facing ?? 0;
  rig.yaw = player.facing;
  player.vel.set(0, 0, 0);
  economy.load(s.economy);
  bank.load(s.bank);
  combat.load(s.weapons || { owned: { pistol: { mag: 12, reserve: 24 } }, current: null }); // everyone starts with a pistol
  missions.load(s.missions);
  if (s.driving) { const c = cars.find((c) => c.owned && Math.hypot(c.pos.x - s.driving[0], c.pos.z - s.driving[1]) < 1); if (c) enterCar(c); }
  if (s.car && CAR_TYPES[s.car.type]) {
    let car = cars.find((c) => c.type === s.car.type && Math.hypot(c.pos.x - s.car.x, c.pos.z - s.car.z) < 3);
    if (!car) car = spawnCar(s.car.type, s.car.x, s.car.z, s.car.h, s.car.color);
    car.vel.set(0, 0);
    enterCar(car);
  }
}

// ---------- menu ----------
function saveGame() { Save.writeSave(snapshot()); hud.el.load.disabled = false; }
function openShopMode() { state.mode = 'shop'; document.exitPointerLock?.(); }
function closeShop() { shop.close(); }
shop.onCloseDefault = () => { if (state.mode === 'shop') startPlaying(); };

function startPlaying() {
  state.mode = 'playing';
  hud.hideMenu();
  input.lock();
}
function pause() {
  if (state.mode !== 'playing') return;
  state.mode = 'paused';
  hud.showMenu(true, Save.hasSave());
}
hud.bindMenu({
  play: () => {
    if (state.mode === 'menu') hud.toast('Добро пожаловать в <b>NOVOGRAD</b>.<br>Рядом припаркованы машины: подойдите и нажмите <b>F</b>.<br>Работа ждёт у Марата в Промзоне — жёлтая <b>М</b> на карте.<br>Зелёные пачки денег: <b>E</b>.', 10);
    startPlaying();
  },
  save: () => { saveGame(); hud.note('Игра сохранена'); },
  abort: () => { if (missions.active) { missions.fail('Миссия прервана'); hud.note('Миссия прервана'); } else hud.note('Нет активной миссии'); },
  load: () => {
    const s = Save.readSave();
    if (!s) { hud.note('Сохранение не найдено'); return; }
    restore(s);
    hud.toast('Игра загружена', 2);
    startPlaying();
  },
  quality: () => {
    const order = ['low', 'medium', 'high'];
    state.settings.quality = order[(order.indexOf(state.settings.quality) + 1) % 3];
    Save.writeSettings(state.settings);
    applyQuality();
  },
  volume: () => {
    const v = state.settings.volume ?? 1, next = v >= 1 ? 0.5 : v > 0 ? 0 : 1;
    state.settings.volume = next; Save.writeSettings(state.settings);
    audio.setVolume(next); hud.setVolume(next);
  },
  newgame: () => {
    restore({ money: START_MONEY, health: 100, time: 10, pos: SPAWN.toArray(), facing: 0, economy: {}, missions: {} });
    hud.toast('Новая игра', 2);
    startPlaying();
  },
});
hud.showMenu(false, Save.hasSave());
addEventListener('pointerdown', () => audio.start());
addEventListener('keydown', () => audio.start());
audio.setVolume(state.settings.volume ?? 1);
hud.setVolume(state.settings.volume ?? 1);
document.addEventListener('pointerlockchange', () => { if (!input.locked) pause(); });
addEventListener('keydown', (e) => {
  // the same key press must not reopen what it just closed
  if (shop.open) { if (e.code === 'Escape' || e.code === 'KeyE') { closeShop(); input.pressed.delete(e.code); } return; }
  if (bigmap.open) { if (e.code === 'Escape' || e.code === 'KeyM') { bigmap.show(false); startPlaying(); input.pressed.delete(e.code); } return; }
  if (e.code !== 'Escape') return;
  if (state.mode === 'playing') { pause(); document.exitPointerLock?.(); } else if (state.mode === 'paused') startPlaying();
});
canvas.addEventListener('click', () => { if (state.mode === 'playing' && !input.locked) input.lock(); });

// ---------- main loop ----------
const timer = new THREE.Timer();
timer.connect(document);
let promptText = '';

function hurt(amount) {
  player.health -= amount;
  state.lastHurt = 0;
}

function updatePlaying(dt) {
  const car = player.vehicle;
  if (input.hit('KeyC')) rig.toggle();
  if (input.hit('KeyM')) { state.mode = 'map'; bigmap.show(true); document.exitPointerLock?.(); return; }

  if (car) {
    const ctl = { throttle: input.key('KeyW') ? 1 : 0, brake: input.key('KeyS') ? 1 : 0, steer: input.axis('KeyD', 'KeyA'), handbrake: input.key('Space') ? 1 : 0 };
    car.update(dt, ctl, city.col);
    if (input.hit('KeyR')) hud.toast(`📻 ${audio.radioNext()}`, 2);
    if (input.hit('KeyH')) car.headlights = !(car.headlights ?? env.night > 0.5);
    if (input.hit('KeyF')) exitCar();
    player.pos.copy(car.pos);
    player.facing = car.heading;
  } else {
    player.update(dt, input, rig.viewYaw, city.col, cars);
    if (input.hit('KeyF')) { const c = nearestCar(); if (c) enterCar(c); }
  }
  const eHit = input.hit('KeyE');
  const bankPrompt = bank.update(dt);
  const actPrompt = missions.update(dt, state.time, eHit) || economy.update(dt, state.time, eHit && !missions.active) || combat.shopUpdate(state.time, eHit && !missions.active) || bankPrompt;
  combat.update(dt);
  if (shop.open) { openShopMode(); return; }
  if (eHit && !player.vehicle && !actPrompt) {
    const p = pickups.nearest(player.pos);
    if (p) { const amt = pickups.collect(p); state.money += amt; hud.toast(`Найдено <b>$${amt}</b>`, 2); }
  }

  traffic.crossing = peds.list.filter((q) => q.state === 'cross');
  traffic.update(dt, player.pos, player);
  const pv = player.vehicle;
  if (police.update(dt, player.pos, pv, pv ? Math.abs(pv.speed) : player.moveSpeed) === 'busted') return bust();
  // armed response: units that stop near a player wanted at 2+ stars deploy officers on foot
  for (const u of police.units) {
    if (u.deployed || police.level < 2 || Math.abs(u.car.speed) > 1.5 || Math.hypot(u.car.pos.x - player.pos.x, u.car.pos.z - player.pos.z) > 40) continue;
    u.deployed = true; officers.spawnFrom(u.car, police.level >= 4 ? 2 : 1 + (Math.random() < 0.5 ? 1 : 0));
  }
  officers.update(dt, { player, col: city.col, police, audio, fx, hurtPlayer: (d) => hurt(d), tracer: (a, b) => combat._tracer(a, b) });
  for (const c of cars) if (!c.driver && c.vel.lengthSq() > 0.0004) c.update(dt, null, city.col);
  peds.update(dt, player.pos, cars, pv, city.col);
  const impact = Math.max(collideVehicles(cars, pv), pv ? pv.lastImpact : 0);
  for (const c of cars) { // crimes from ramming
    if (!pv || c.hitBy !== pv) continue;
    c.hitBy = null;
    if (c.onRam) { c.onRam(c.bump || 0); c.bump = 0; continue; }
    if (c.spec.police && (c.driver === 'cop' || c.ai)) police.crime('copram', 1, c.pos);
    else if (c.ai || c.driver === 'cop') police.crime('ram', 1, c.pos, true);
  }
  if (!pv) { // run over by a car while on foot
    for (const c of cars) {
      const sp = Math.abs(c.speed);
      if (sp < 5 || Math.abs(c.pos.x - player.pos.x) > 5 || Math.abs(c.pos.z - player.pos.z) > 5) continue;
      if (c.circles().some((p) => Math.hypot(p.x - player.pos.x, p.z - player.pos.z) < c.radius + 0.6)) {
        if (state.lastHurt > 0.8) { hurt(sp * 2.2); audio.impact(sp); }
        player.vel.x = c.vel.x * 0.8; player.vel.z = c.vel.y * 0.8; player.vel.y = 3; player.grounded = false;
      }
    }
  }
  if (player.vehicle && impact > 9) hurt((impact - 9) * 2.5);
  if (impact > 2.5 && state.time - (state.lastBang || 0) > 0.25) { audio.impact(impact); state.lastBang = state.time; }

  // Health: regenerate slowly after 6 s without damage.
  state.lastHurt += dt;
  if (player.health < 100 && state.lastHurt > 6 && player.health > 0) player.health = Math.min(100, player.health + dt * 2);
  if (player.health <= 0) die();
  if (player.vehicle?.drowned && Math.abs(player.vehicle.speed) < 8) { hud.toast('Машина утонула', 2); exitCar(); }

  // Interaction prompt.
  promptText = actPrompt;
  if (promptText) { /* shop / mission prompt wins */ } else if (player.vehicle) {
    if (Math.abs(player.vehicle.speed) < 1) promptText = '<b>F</b> — выйти из машины';
  } else {
    const p = pickups.nearest(player.pos);
    if (p) promptText = `<b>E</b> — подобрать $${p.amount}`;
    else { const c = nearestCar(); if (c) promptText = `<b>F</b> — ${c.spec.police ? 'угнать полицейскую' : c.driver === 'ai' ? 'угнать' : 'сесть в'} ${c.spec.name}`; }
  }
}

function bust() {
  if (state.mode === 'dead') return;
  const fee = Math.round(state.money * 0.15) + police.level * 100;
  state.money = Math.max(0, state.money - fee);
  if (player.vehicle) { player.vehicle.vel.set(0, 0); player.vehicle.driver = null; player.vehicle = null; player.mesh.visible = true; }
  police.clear();
  missions.fail('Вас арестовали');
  state.mode = 'dead';
  state.deadTimer = 3.5;
  hud.showDead(fee, true, true);
}

// Headless test hook: advance gameplay without rendering.
window.__game.step = (dt, n = 1) => { for (let k = 0; k < n; k++) { if (state.mode === 'playing') updatePlaying(dt); else if (state.mode === 'dead') updateDead(dt); if (state.mode !== 'menu') rig.update(dt, input, player, city.col); lights.update(dt); carEffects(dt); fx.update(dt); input.endFrame(); } };

function die() {
  if (state.mode === 'dead') return;
  police.clear();
  missions.fail('Вы погибли');
  const fee = Math.round(state.money * 0.1);
  state.money -= fee;
  if (player.vehicle) { player.vehicle.vel.set(0, 0); player.vehicle.driver = null; player.vehicle = null; player.mesh.visible = true; }
  state.mode = 'dead';
  state.deadTimer = 3.5;
  hud.showDead(fee, true);
}

function updateDead(dt) {
  if ((state.deadTimer -= dt) > 0) return;
  hud.showDead(0, false);
  player.health = 100;
  const home = economy.nearestHome(player.pos);
  if (home) player.pos.set(home.pos.x, CURB, home.pos.z); else player.pos.copy(SPAWN);
  player.vel.set(0, 0, 0);
  state.mode = 'playing';
}

function frame(timestamp) {
  timer.update(timestamp);
  const dt = Math.min(timer.getDelta(), 0.05);
  state.time += dt;
  if (state.mode === 'playing') updatePlaying(dt);
  else if (state.mode === 'dead') updateDead(dt);

  const q = QUALITY[state.settings.quality];
  if (state.mode !== 'paused') {
    if (state.mode !== 'menu') rig.update(dt, input, player, city.col);
    else { // attract mode: slow orbit over downtown
      const a = state.time * 0.05;
      camera.position.set(Math.sin(a) * 300, 150, Math.cos(a) * 300);
      camera.lookAt(0, 30, 0);
    }
    env.update(dt, player.pos, camera, q);
    city.region.wild.setFar(QUALITY[state.settings.quality].far);
    city.region.update(dt, timestamp / 1000, camera.position);
    pickups.update(dt, state.time);
    lights.update(dt);
    if (state.mode === 'playing') carEffects(dt);
    fx.update(dt);
    flash.intensity *= Math.exp(-dt * 6);
  }
  if (player.vehicle) player.sit();

  // Car lights (player car gets a real spotlight).
  const night = env.night > 0.5;
  for (const c of cars) {
    const on = c === player.vehicle ? c.headlights ?? night : (c.ai || c.driver === 'cop') && night;
    const braking = c === player.vehicle ? input.key('KeyS') && c.speed > 0.5 : !!c.ai?.braking;
    c.setLights(on, braking, state.time);
  }
  const pc = player.vehicle;
  if (pc && (pc.headlights ?? night)) {
    const f = pc.forward;
    headlight.position.set(pc.pos.x + f.x * (pc.spec.L / 2), pc.pos.y + 0.8, pc.pos.z + f.y * (pc.spec.L / 2));
    headlight.target.position.set(pc.pos.x + f.x * 25, pc.pos.y - 1, pc.pos.z + f.y * 25);
    headlight.intensity = 400;
  } else headlight.intensity = 0;

  // Draw-distance culling of city blocks.
  const far2 = (q.far + 120) ** 2;
  for (const ch of city.chunks) ch.visible = ch.userData.center.distanceToSquared(camera.position) < far2;
  const carFar2 = Math.min(q.far, 260) ** 2;
  for (const c of cars) { const d2 = c.pos.distanceToSquared(camera.position); c.mesh.visible = d2 < carFar2; c.setFar(d2 > 55 * 55); }

  if (state.mode !== 'menu') {
    hud.update(dt, {
      money: state.money, clock: env.clock, weather: WEATHER_NAMES[env.weather], health: player.health,
      district: DISTRICT_NAMES[districtAt(player.pos.x, player.pos.z)], car: player.vehicle, prompt: promptText,
      wanted: police.level, seen: police.seen,
    });
    const markers = pickups.items.filter((i) => i.timer <= 0).map((i) => ({ x: i.mesh.position.x, z: i.mesh.position.z, color: '#4cd964', r: 4 }));
    const flash = Math.floor(state.time * 4) % 2;
    markers.push(...economy.markers(), ...combat.markers(), ...bank.markers(), ...missions.markers());
    for (const u of police.units) if (police.level > 0) markers.push({ x: u.car.pos.x, z: u.car.pos.z, color: flash ? '#ff3b30' : '#2f7bff', r: 5 });
    // GPS: route to the mission target, else to the map waypoint
    const tgt = missions.active ? missions.markers()[0] : state.waypoint;
    if (state.waypoint && !missions.active && Math.hypot(state.waypoint.x - player.pos.x, state.waypoint.z - player.pos.z) < 15) { state.waypoint = null; hud.toast('Вы на месте', 1.5); }
    if ((gps.timer -= dt) <= 0) { gps.timer = 0.5; gps.line = tgt ? route(player.pos, tgt) : null; if (gps.line && !missions.active) gps.line.color = '#c77dff'; }
    if (!tgt) gps.line = null;
    if (state.waypoint) markers.push({ x: state.waypoint.x, z: state.waypoint.z, color: '#c77dff', r: 7, edge: true });
    const facingNow = player.vehicle ? player.vehicle.heading : player.facing;
    minimap.draw(player.pos.x, player.pos.z, rig.viewYaw, facingNow, markers, gps.line);
    if (state.mode === 'map') bigmap.draw(player.pos.x, player.pos.z, facingNow, markers, gps.line, [['#ffcc00', 'Миссии'], ['#3fa9ff', 'Автосалон'], ['#c77dff', 'Ателье / метка'], ['#2ec4b6', 'Банк'], ['#e63946', 'Оружейный'], ['#ff9f1c', 'Скупка машин'], ['#4cd964', 'Ваш дом / деньги'], ['#ddd', 'Недвижимость на продажу']]);
  }

  // Audio
  let sirenDist = 1e9;
  if (police.level > 0) for (const u of police.units) sirenDist = Math.min(sirenDist, u.car.pos.distanceTo(player.pos));
  const pcar = player.vehicle, fw = pcar?.forward;
  audio.update(dt, {
    mode: state.mode === 'menu' ? 'menu' : state.mode === 'paused' ? 'paused' : pcar ? 'car' : 'foot',
    car: pcar, throttle: pcar && input.key('KeyW') ? 1 : 0, night: env.night, rain: env.rainAmount, sirenDist,
    slip: pcar ? Math.abs(pcar.vel.x * -fw.y + pcar.vel.y * fw.x) + (input.key('Space') && Math.abs(pcar.speed) > 5 ? 6 : 0) : 0,
  });
  if (!pcar && player.grounded && state.mode === 'playing') {
    const stride = player.moveSpeed > 4 ? 1.7 : 1.3;
    if (player.stepDistance - (state.lastStep || 0) > stride) { state.lastStep = player.stepDistance; audio.footstep(player.moveSpeed > 4); }
  }

  if (state.settings.quality === 'low') renderer.render(scene, camera);
  else {
    bloom.strength = 0.1 + env.night * 0.38;
    gtao.enabled = state.settings.quality === 'high';
    grade.uniforms.night.value = env.night;
    composer.render();
  }
  input.endFrame();
}
renderer.setAnimationLoop(frame);
