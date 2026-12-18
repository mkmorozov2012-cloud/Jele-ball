import * as THREE from 'three';
import { walk } from './places.js';
import { Beacon } from './beacons.js';

// Firearms, aiming, hit tests and the gun shop.
export const GUNS = {
  pistol: { name: 'Пистолет «Оса»', price: 600, dmg: 34, rate: 0.28, mag: 12, spread: 0.012, pellets: 1, range: 90, ammo: [60, 36], len: 0.2 },
  smg: { name: 'ПП «Шершень»', price: 2500, dmg: 19, rate: 0.085, mag: 30, spread: 0.03, pellets: 1, range: 70, auto: true, ammo: [120, 90], len: 0.38 },
  shotgun: { name: 'Дробовик «Бур»', price: 3500, dmg: 14, rate: 0.85, mag: 6, spread: 0.07, pellets: 8, range: 35, ammo: [100, 24], len: 0.75 },
  rifle: { name: 'Карабин «Вектор»', price: 6000, dmg: 40, rate: 0.13, mag: 30, spread: 0.014, pellets: 1, range: 140, auto: true, ammo: [180, 90], len: 0.85 },
};
const ORDER = ['pistol', 'smg', 'shotgun', 'rifle'];
export const GUNSHOP = { name: 'Оружейный «Калибр»', pos: walk(6, 4, 's', 0.5) };

// Gun prop: barrel along +z.
export function gunMesh(kind) {
  const g = new THREE.Group(), L = GUNS[kind]?.len || 0.2;
  const metal = new THREE.MeshStandardMaterial({ color: '#1d1f22', roughness: 0.35, metalness: 0.8 });
  const grip = new THREE.MeshStandardMaterial({ color: '#3a2c22', roughness: 0.8 });
  const body = new THREE.Mesh(new THREE.BoxGeometry(0.035, 0.07, L), metal); body.position.z = L / 2 - 0.05; g.add(body);
  const h = new THREE.Mesh(new THREE.BoxGeometry(0.03, 0.1, 0.045), grip); h.position.set(0, -0.07, 0); h.rotation.x = 0.25; g.add(h);
  if (L > 0.3) { const st = new THREE.Mesh(new THREE.BoxGeometry(0.04, 0.08, 0.22), grip); st.position.set(0, -0.02, -0.14); g.add(st); }
  g.traverse((o) => { if (o.isMesh) o.castShadow = true; });
  return g;
}

// Point the right arm of a rig along a world direction (after the animation mixer ran).
const _q = new THREE.Quaternion(), _q2 = new THREE.Quaternion(), _v = new THREE.Vector3(), _w = new THREE.Vector3();
const Y = new THREE.Vector3(0, 1, 0);
export function poseAim(root, dir) {
  const ua = root.userData.ua || (root.userData.ua = root.getObjectByName('upperarm_r'));
  const la = root.userData.la || (root.userData.la = root.getObjectByName('lowerarm_r'));
  if (!ua || !la) return null;
  for (const b of [ua, la]) {
    b.updateWorldMatrix(true, false);
    b.getWorldQuaternion(_q);
    _v.copy(Y).applyQuaternion(_q);                       // bone axis in world
    _q2.setFromUnitVectors(_v, dir).multiply(_q);         // rotate it onto the aim direction
    b.parent.getWorldQuaternion(_q).invert();
    b.quaternion.copy(_q.multiply(_q2));
  }
  la.updateWorldMatrix(true, true);
  const hand = root.userData.hand || (root.userData.hand = root.getObjectByName('hand_r'));
  return hand ? hand.getWorldPosition(_w) : null;
}

// Ray vs upright cylinder (people). Returns distance or Infinity.
function hitCylinder(o, d, x, y, z, r, h) {
  const ox = o.x - x, oz = o.z - z, a = d.x * d.x + d.z * d.z;
  if (a < 1e-8) return Infinity;
  const b = ox * d.x + oz * d.z, c = ox * ox + oz * oz - r * r, disc = b * b - a * c;
  if (disc < 0) return Infinity;
  const t = (-b - Math.sqrt(disc)) / a;
  if (t < 0) return Infinity;
  const yy = o.y + d.y * t;
  return yy >= y && yy <= y + h ? t : Infinity;
}

// ctx: { scene, camera, player, rig, input, peds, cars, col, police, audio, fx, hud, money, shop, officers, flash }
export class Combat {
  constructor(ctx) {
    this.ctx = ctx;
    this.owned = { pistol: { mag: 12, reserve: 24 } }; // kind -> { mag, reserve }; a fresh game starts with a pistol
    this.current = null;      // null = fists
    this.cool = 0; this.reloadT = 0;
    this.aiming = false;
    this.beacon = new Beacon(ctx.scene, '#e63946');
    this.beacon.set(GUNSHOP.pos.x, 0.15, GUNSHOP.pos.z);
    this.prop = null;
    this.tracers = [];
    this.tracerMat = new THREE.LineBasicMaterial({ color: 0xffe0a0, transparent: true, opacity: 0.9 });
    this.el = document.getElementById('weapon');
    this.cross = document.getElementById('crosshair');
  }

  serialize() { return { owned: this.owned, current: this.current }; }
  load(s) { this.owned = s?.owned || {}; this.current = s?.current && this.owned[s.current] ? s.current : null; this._equip(); }

  give(kind, rounds) {
    const g = GUNS[kind];
    if (!this.owned[kind]) this.owned[kind] = { mag: g.mag, reserve: 0 };
    this.owned[kind].reserve += rounds;
    this.current = kind; this._equip();
  }

  _equip() {
    if (this.prop) { this.prop.removeFromParent(); this.prop = null; }
    if (this.current) { this.prop = gunMesh(this.current); this.ctx.scene.add(this.prop); }
  }

  markers() { return [{ x: GUNSHOP.pos.x, z: GUNSHOP.pos.z, color: '#e63946', r: 8, label: 'О' }]; }

  // Gun shop prompt (called with the other shop prompts).
  shopUpdate(t, eHit) {
    this.beacon.update(t);
    const { player } = this.ctx;
    if (player.vehicle || !this.beacon.inside(player.pos)) return '';
    if (eHit) this.openShop();
    return `<b>E</b> — ${GUNSHOP.name}`;
  }

  openShop() {
    const { shop, money, police } = this.ctx;
    if (police.level > 0) { this.ctx.hud.toast('Продавец не обслуживает тех, кого ищет полиция', 2.5); return; }
    const items = [];
    for (const k of ORDER) {
      const g = GUNS[k], own = this.owned[k];
      items.push(own
        ? { name: `Патроны: ${g.name}`, info: `+${g.ammo[1]} шт. (сейчас ${own.mag + own.reserve})`, price: g.ammo[0], label: 'Купить', disabled: money.get() < g.ammo[0],
            action: () => { money.add(-g.ammo[0], 'Патроны'); own.reserve += g.ammo[1]; this.openShop(); } }
        : { name: g.name, info: `Урон ${g.dmg}${g.pellets > 1 ? '×' + g.pellets : ''}, магазин ${g.mag}${g.auto ? ', автомат' : ''}`, price: g.price, disabled: money.get() < g.price,
            action: () => { money.add(-g.price, 'Оружие'); this.give(k, g.mag * 2); this.openShop(); } });
    }
    items.push({ name: 'Бронежилет', info: 'Полное здоровье', price: 300, disabled: money.get() < 300 || this.ctx.player.health >= 100,
      action: () => { money.add(-300, 'Бронежилет'); this.ctx.player.health = 100; this.openShop(); } });
    shop.show(GUNSHOP.name, '1–4 — выбор оружия, 0 — руки, ПКМ — прицел, ЛКМ — огонь, R — перезарядка.', items);
  }

  // Per frame while playing (after the player moved).
  update(dt) {
    const { input, player, rig } = this.ctx;
    this.cool -= dt;
    // select
    const keys = ['Digit0', 'Digit1', 'Digit2', 'Digit3', 'Digit4'];
    keys.forEach((k, i) => { if (input.hit(k)) { const kind = i ? ORDER[i - 1] : null; if (!kind || this.owned[kind]) { this.current = kind; this._equip(); } } });
    if (input.wheel && !player.vehicle) {
      const list = [null, ...ORDER.filter((k) => this.owned[k])];
      const i = (list.indexOf(this.current) + Math.sign(input.wheel) + list.length) % list.length;
      if (list[i] !== this.current) { this.current = list[i]; this._equip(); }
    }
    const g = this.current && GUNS[this.current], st = g && this.owned[this.current];
    const onFoot = !player.vehicle && !player.swimming;
    this.aiming = !!(g && onFoot && input.mouse[2]);
    player.aiming = this.aiming;
    if (this.prop) this.prop.visible = onFoot;
    // reload
    if (g && onFoot && this.reloadT <= 0 && st.mag < g.mag && st.reserve > 0 && (input.hit('KeyR') || st.mag === 0)) { this.reloadT = 1.4; this.ctx.audio.click(); }
    if (this.reloadT > 0 && (this.reloadT -= dt) <= 0) { const n = Math.min(g ? g.mag - st.mag : 0, st?.reserve || 0); if (st) { st.mag += n; st.reserve -= n; } }
    // fire
    const trigger = g && onFoot && (g.auto ? input.mouse[0] : input.clicks.has(0));
    if (trigger && this.cool <= 0 && this.reloadT <= 0) {
      if (st.mag > 0) { this.fire(g); st.mag--; this.cool = g.rate; }
      else if (input.clicks.has(0)) this.ctx.audio.click();
    }
    // body and arm
    if (this.aiming || this.cool > -0.4) player.facing = rig.viewYaw;
    if (this.prop && onFoot) this._placeProp();
    // tracers fade
    for (const t of [...this.tracers]) { t.life -= dt; t.line.material.opacity = Math.max(0, t.life / 0.06); if (t.life <= 0) { t.line.removeFromParent(); t.line.geometry.dispose(); this.tracers.splice(this.tracers.indexOf(t), 1); } }
    // HUD
    if (this.el) {
      this.el.classList.toggle('hidden', !g);
      if (g) this.el.innerHTML = `${g.name}<b>${this.reloadT > 0 ? '…' : st.mag}</b><span>/ ${st.reserve}</span>`;
    }
    this.cross?.classList.toggle('hidden', !this.aiming);
  }

  _aimDir(out) { return this.ctx.camera.getWorldDirection(out); }

  _placeProp() {
    const { player } = this.ctx;
    const dir = this._aimDir(_w.clone());
    const armed = this.aiming || this.cool > -0.4;
    const hand = armed && player.rig ? poseAim(player.rig.root, dir) : null;
    const root = player.rig?.root;
    const h = hand || root?.getObjectByName('hand_r')?.getWorldPosition(new THREE.Vector3()) || player.pos;
    this.prop.position.copy(h);
    if (armed) this.prop.quaternion.setFromUnitVectors(new THREE.Vector3(0, 0, 1), dir);
    else this.prop.quaternion.setFromEuler(new THREE.Euler(Math.PI / 2, player.facing, 0, 'YXZ'));
  }

  fire(g) {
    const { camera, player, peds, cars, col, police, audio, fx, officers, flash } = this.ctx;
    audio.shot(this.current);
    const muzzle = this.prop ? this.prop.localToWorld(new THREE.Vector3(0, 0.02, g.len)) : player.pos.clone().setY(player.pos.y + 1.4);
    flash.position.copy(muzzle); flash.intensity = 30; setTimeout(() => (flash.intensity = 0), 45);
    const o = camera.getWorldPosition(new THREE.Vector3()), base = this._aimDir(new THREE.Vector3());
    // start the ray at the player (not behind the camera) so walls behind us are ignored
    o.addScaledVector(base, Math.max(0, o.distanceTo(player.pos) - 0.3));
    for (let k = 0; k < g.pellets; k++) {
      const d = base.clone().add(new THREE.Vector3((Math.random() - 0.5) * 2 * g.spread, (Math.random() - 0.5) * 2 * g.spread, (Math.random() - 0.5) * 2 * g.spread)).normalize();
      let best = col.raycast(o, d, g.range), hit = null;
      if (d.y < -1e-3) { const tg = (o.y - 0.05) / -d.y; if (tg < best) { best = tg; hit = { ground: true }; } }
      for (const q of peds.list) {
        if (q.state === 'down') continue;
        const t = hitCylinder(o, d, q.x, q.y, q.z, 0.35, 1.8);
        if (t < best) { best = t; hit = { ped: q }; }
      }
      for (const q of officers.list) {
        if (q.hp <= 0) continue;
        const t = hitCylinder(o, d, q.x, q.y, q.z, 0.38, 1.85);
        if (t < best) { best = t; hit = { cop: q }; }
      }
      for (const c of cars) {
        if (c === player.vehicle || Math.abs(c.pos.x - o.x) > g.range || Math.abs(c.pos.z - o.z) > g.range) continue;
        for (const p of c.circles()) { const t = hitCylinder(o, d, p.x, c.pos.y, p.z, c.radius, c.spec.H); if (t < best) { best = t; hit = { car: c }; } }
      }
      const at = o.clone().addScaledVector(d, best);
      this._tracer(muzzle, at);
      if (!hit) { if (best < g.range) fx.emit(at.x, at.y, at.z, 'dust', 2); continue; }
      if (hit.ground) fx.emit(at.x, at.y, at.z, 'dust', 2);
      if (hit.car) {
        fx.emit(at.x, at.y, at.z, 'spark', 4);
        hit.car.damage(g.dmg * 0.25 + 4);
        if (hit.car.spec.police) police.crime('shootcop', 2, hit.car.pos);
      }
      if (hit.ped) {
        fx.emit(at.x, at.y, at.z, 'blood', 6);
        const q = hit.ped;
        q.hp = (q.hp ?? 100) - g.dmg * (at.y - q.y > 1.5 ? 2.5 : 1);
        if (q.hp <= 0) { peds.kill(q, d.x, d.z); police.crime('murder', 2, at); this.ctx.money.add(Math.floor(Math.random() * 40), 'Выпало'); }
      }
      if (hit.cop) {
        fx.emit(at.x, at.y, at.z, 'blood', 6);
        officers.hurt(hit.cop, g.dmg * (at.y - hit.cop.y > 1.5 ? 2.5 : 1), d);
        police.crime('shootcop', 2, at);
      }
    }
    peds.scare(player.pos.x, player.pos.z, 45);
    police.crime('gunfire', 1, player.pos, true);
  }

  _tracer(a, b) {
    const geo = new THREE.BufferGeometry().setFromPoints([a, b]);
    const line = new THREE.Line(geo, this.tracerMat.clone());
    this.ctx.scene.add(line);
    this.tracers.push({ line, life: 0.06 });
  }
}
