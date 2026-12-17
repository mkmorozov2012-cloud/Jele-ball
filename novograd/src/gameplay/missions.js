import { Beacon } from './beacons.js';
import { walk, lane } from './places.js';
import { groundY } from '../world/city.js';
import { HIGHWAY } from '../config.js';
import { Driver } from '../ai/driver.js';
import { characterReady, createCharacter } from '../player/character.js';

const $ = (id) => document.getElementById(id);
const HQ = walk(2, 7, 's', 0.3);            // Marat, the fixer
const HQ_GARAGE = lane(2, 7, 's', 0.2);
const ADDRESSES = [walk(3, 3, 'e', 0.5), walk(6, 6, 'w', 0.3), walk(1, 2, 'n', 0.5), walk(8, 7, 's', 0.6), walk(5, 8, 'e', 0.4), walk(2, 4, 'w', 0.7),
  walk(7, 4, 'n', 0.3), walk(4, 1, 's', 0.5), walk(9, 5, 'w', 0.5), walk(0, 3, 'e', 0.4), walk(6, 9, 'n', 0.5), walk(3, 6, 's', 0.6)];

// ---------- step builders ----------
// Every step: { text, target(m) -> {x,z}|null, radius, enter?(m), update(m, dt) -> true | false | 'fail:<reason>' }
function reach(text, pos, { radius = 4, car = null, stop = false } = {}) {
  return {
    text, radius, target: (m) => (typeof pos === 'function' ? pos(m) : pos),
    update(m) {
      const pv = m.ctx.player.vehicle;
      if (car) {
        const need = typeof car === 'string' ? m.vars[car] : null;
        if (need && !m.ctx.cars.includes(need)) return 'fail:Машина потеряна';
        if (need?.wrecked) return 'fail:Машина уничтожена';
        if (need ? pv !== need : !pv) { m.hint = need ? 'Вернитесь в машину' : 'Нужна машина'; m.hintTarget = need?.pos; return false; }
      }
      m.hint = null; m.hintTarget = null;
      const p = this.target(m), pp = m.ctx.player.pos;
      if (Math.hypot(p.x - pp.x, p.z - pp.z) > radius) return false;
      if (stop && pv && Math.abs(pv.speed) > 2) { m.hint = 'Остановитесь'; return false; }
      return true;
    },
  };
}
const getIn = (text, key) => ({
  text, radius: 3, target: (m) => m.vars[key].pos,
  update: (m) => (!m.ctx.cars.includes(m.vars[key]) ? 'fail:Машина потеряна' : m.vars[key].wrecked ? 'fail:Машина уничтожена' : m.ctx.player.vehicle === m.vars[key]),
});
const loseCops = (text, key = null) => ({
  text, target: () => null,
  update: (m) => (key && !m.ctx.cars.includes(m.vars[key]) ? 'fail:Машина потеряна' : m.ctx.police.level === 0),
});
const call = (fn) => ({ text: '', target: () => null, update: (m) => { fn(m); return true; } });
const ram = (text, key) => ({
  text, radius: 3.5, target: (m) => m.vars[key].pos,
  update(m) {
    const c = m.vars[key], pp = m.ctx.player.pos;
    if (!m.ctx.cars.includes(c)) return 'fail:Цель потеряна';
    if (Math.hypot(c.pos.x - pp.x, c.pos.z - pp.z) > 280) return 'fail:Цель скрылась';
    return c.hp <= 0;
  },
});
const timer = (sec) => call((m) => { m.timeLeft = sec; });

// Spawns a car for the mission; it is removed again on failure unless the player sits in it.
function missionCar(m, key, type, p, color) {
  const c = m.ctx.spawnCar(type, p.x, p.z, p.h, color);
  c.mission = true;
  m.vars[key] = c;
  m.spawned.push(c);
  return c;
}
// Turns a car into a fleeing NPC driver that can be rammed to a stop.
function makeFleeing(m, key, car, vmax, hp = 100) {
  car.ai = null; car.driver = 'npc'; car.hp = hp;
  car.onRam = (bump) => { car.hp -= bump * 4; };
  m.vars[key] = car;
  m.fleeing.push({ car, driver: new Driver(car), vmax, calm: true });
}
const say = (m, who, text, sec = 7) => m.ctx.hud.toast(`<b>${who}:</b> «${text}»`, sec);

// ---------- missions ----------
export const MISSIONS = [
  {
    id: 'm1', kind: 'story', title: 'Новенький', start: HQ, label: 'М', reward: 3000,
    build: (m) => {
      say(m, 'Марат', 'Значит, ты новенький. Проверим. На Серебряных холмах стоит белый фургон Volna. Пригони его ко мне в гараж. Тихо.', 9);
      missionCar(m, 'van', 'volna', lane(6, 1, 's', 0.5), '#f4f6f6');
      return [
        getIn('Угоните фургон Volna на Серебряных холмах', 'van'),
        reach('Пригоните фургон в Гараж 13', HQ_GARAGE, { car: 'van', stop: true, radius: 5 }),
        call((m) => { m.ctx.dropCar(m.vars.van); m.ctx.removeCar(m.vars.van); say(m, 'Марат', 'Неплохо для начала. Заходи ещё.', 5); }),
      ];
    },
  },
  {
    id: 'm2', kind: 'story', requires: 'm1', title: 'Посылка', start: HQ, label: 'М', reward: 5000,
    build: (m) => {
      say(m, 'Марат', 'Курьер ждёт в Деловом центре. Забери посылку и отвези на Серебряные холмы. У клиента мало терпения: две с половиной минуты.', 9);
      return [
        reach('Заберите посылку у курьера в Деловом центре', walk(4, 4, 'e', 0.5), { radius: 3, stop: true }),
        call((m) => m.ctx.hud.toast('Посылка у вас. Время пошло!', 3)),
        timer(150),
        reach('Доставьте посылку на Серебряные холмы', walk(8, 2, 'w', 0.5), { radius: 3, stop: true }),
      ];
    },
  },
  {
    id: 'm3', kind: 'story', requires: 'm2', title: 'Горячий груз', start: HQ, label: 'М', reward: 9000,
    build: (m) => {
      say(m, 'Марат', 'На складе в Промзоне стоит пикап с моим грузом. Его пасут копы. Забери, сбрось хвост и пригони сюда.', 9);
      missionCar(m, 'truck', 'gruz', lane(0, 9, 'n', 0.5), '#a04000');
      return [
        getIn('Заберите пикап Gruz на складе', 'truck'),
        call((m) => { m.ctx.police.crime('mission', 2, m.ctx.player.pos); }),
        loseCops('Оторвитесь от полиции', 'truck'),
        reach('Пригоните пикап в Гараж 13', HQ_GARAGE, { car: 'truck', stop: true, radius: 5 }),
        call((m) => { m.ctx.dropCar(m.vars.truck); m.ctx.removeCar(m.vars.truck); }),
      ];
    },
  },
  {
    id: 'm4', kind: 'story', requires: 'm3', title: 'Комета', start: HQ, label: 'М', reward: 20000, final: true,
    build: (m) => {
      say(m, 'Марат', 'Один мажор задолжал мне. Катается по центру на фиолетовом Komet. Останови его — машина пойдёт в счёт долга.', 9);
      const c = missionCar(m, 'komet', 'komet', lane(4, 3, 'e', 0.5), '#8e44ad');
      makeFleeing(m, 'komet', c, 26, 100);
      return [
        reach('Найдите Komet в Деловом центре', (m) => m.vars.komet.pos, { radius: 45 }),
        call((m) => { m.fleeing[0].calm = false; m.fleeing[0].vmax = 34; m.ctx.hud.toast('Он вас заметил!', 2); }),
        ram('Таранте Komet, пока он не остановится', 'komet'),
        call((m) => { m.ctx.police.crime('mission', 2, m.ctx.player.pos); }),
        getIn('Заберите Komet', 'komet'),
        loseCops('Оторвитесь от полиции', 'komet'),
        reach('Пригоните Komet в Гараж 13', HQ_GARAGE, { car: 'komet', stop: true, radius: 5 }),
        call((m) => { m.ctx.dropCar(m.vars.komet); m.ctx.removeCar(m.vars.komet); say(m, 'Марат', 'Ты теперь свой. Город твой — бери, что хочешь.', 7); }),
      ];
    },
  },
  {
    id: 'race', kind: 'race', title: 'Кольцевая гонка', start: { x: -4, z: 520 }, label: 'Г', reward: 2500, inCar: true, repeat: true,
    build: (m) => {
      const H = HIGHWAY;
      const cps = [[0, H], [H, H], [H, 0], [H, -H], [0, -H], [-H, -H], [-H, 0], [-H, H], [0, H], [-4, 520]];
      m.ctx.hud.toast('Круг по кольцевой трассе. Лимит — 2 мин 40 с.', 4);
      return [timer(160), ...cps.map(([x, z], i) => reach(`Чекпоинт ${i + 1} из ${cps.length}`, { x, z }, { radius: 14, car: true }))];
    },
  },
  {
    id: 'taxi', kind: 'job', title: 'Ночное такси', start: walk(5, 4, 'w', 0.3), label: 'Т', reward: 600, repeat: true,
    build: (m) => {
      const taxi = missionCar(m, 'taxi', 'taxi', lane(5, 4, 'w', 0.55), '#f2c200');
      taxi.mission = false; // the player may keep the cab
      const steps = [getIn('Сядьте в такси', 'taxi')];
      let from = lane(5, 4, 'w', 0.55);
      for (let k = 0; k < 3; k++) {
        const pick = m.pick(ADDRESSES, from, 120, 320), drop = m.pick(ADDRESSES, pick, 150, 380);
        const fare = 250 + Math.round(Math.hypot(drop.x - pick.x, drop.z - pick.z) / 2);
        steps.push(
          call((m) => m.figure(pick)),
          reach(`Заберите пассажира (${k + 1}/3)`, pick, { radius: 7, car: 'taxi', stop: true }),
          call((m) => { m.clearFigures(); m.timeLeft = Math.round(Math.hypot(drop.x - pick.x, drop.z - pick.z) / 9 + 25); }),
          reach(`Отвезите пассажира (${k + 1}/3)`, drop, { radius: 7, car: 'taxi', stop: true }),
          call((m) => { const tip = Math.max(0, Math.round(m.timeLeft * 6)); m.timeLeft = null; m.ctx.money.add(fare + tip, 'Поездка'); }),
        );
        from = drop;
      }
      return steps;
    },
  },
  {
    id: 'parcel', kind: 'job', title: 'Доставка', start: walk(5, 6, 'n', 0.4), label: 'П', reward: 1800, repeat: true,
    build: (m) => {
      m.ctx.hud.toast('Три посылки, четыре минуты. Транспорт — любой.', 4);
      const steps = [timer(240)];
      let from = walk(5, 6, 'n', 0.4);
      for (let k = 0; k < 3; k++) {
        const to = m.pick(ADDRESSES, from, 100, 300);
        steps.push(reach(`Доставьте посылку ${k + 1} из 3`, to, { radius: 3.5, stop: true }), call((m) => m.ctx.hud.toast(`Посылка ${k + 1} доставлена`, 2)));
        from = to;
      }
      return steps;
    },
  },
  {
    id: 'thief', kind: 'random', title: 'Угонщик', reward: 1000, repeat: true,
    build: (m) => {
      m.ctx.hud.toast('<b>Рация:</b> рядом угнана машина! Остановите угонщика — награда $1000.', 6);
      makeFleeing(m, 'thief', m.vars.target, 24, 60);
      m.fleeing[0].calm = false;
      return [ram('Остановите угнанную машину', 'thief')];
    },
  },
];

// ---------- runner ----------
export class Missions {
  constructor(ctx) {
    this.ctx = ctx;
    this.done = new Set();
    this.best = {};
    this.active = null;
    this.randomTimer = 150;
    this.starts = MISSIONS.filter((d) => d.start).map((d) => ({ def: d, beacon: new Beacon(ctx.scene, '#ffcc00', d.inCar ? 6 : 1.5) }));
    for (const s of this.starts) s.beacon.set(s.def.start.x, groundY(s.def.start.x, s.def.start.z), s.def.start.z);
    this.target = new Beacon(ctx.scene, '#ffcc00', 4, 6);
    this.target.hide();
    this.el = { box: $('mission'), title: $('missionTitle'), text: $('missionText'), timer: $('missionTimer'), banner: $('banner'), top: $('bannerTop'), main: $('bannerMain'), sub: $('bannerSub') };
    this.bannerTime = 0;
    // Marat stands by his garage.
    this.marat = null;
    if (characterReady()) {
      this.marat = createCharacter({ Jacket: '#3b2f2a', Shirt: '#c8b88a', Pants: '#222', Hair: '#111', Skin: '#b88866' });
      this.marat.root.position.set(HQ.x + 1.6, groundY(HQ.x, HQ.z), HQ.z + 0.8);
      this.marat.root.rotation.y = -Math.PI / 2;
      this.marat.play('Idle');
      ctx.scene.add(this.marat.root);
    }
  }

  serialize() { return { done: [...this.done], best: this.best }; }
  load(d = {}) { this.done = new Set(d.done || []); this.best = d.best || {}; if (this.active) this.fail(null); }

  available(def) {
    if (def.kind === 'random') return false;
    if (!def.repeat && this.done.has(def.id)) return false;
    if (def.requires && !this.done.has(def.requires)) return false;
    if (def.kind === 'story') return MISSIONS.filter((d) => d.kind === 'story' && this.available0(d))[0] === def;
    return true;
  }
  available0(def) { return !(this.done.has(def.id)) && (!def.requires || this.done.has(def.requires)); }

  start(def, vars = {}) {
    const m = {
      def, ctx: this.ctx, vars, spawned: [], fleeing: [], figures: [], timeLeft: null, hint: null, i: 0, t: 0,
      pick: (list, from, min, max) => { const ok = list.filter((p) => { const d = Math.hypot(p.x - from.x, p.z - from.z); return d >= min && d <= max; }); return (ok.length ? ok : list)[Math.floor(Math.random() * (ok.length || list.length))]; },
      figure: (p) => { if (!characterReady()) return; const f = createCharacter({ Jacket: '#8a7a5a', Pants: '#333' }); f.root.position.set(p.x, groundY(p.x, p.z), p.z); f.play('Idle'); this.ctx.scene.add(f.root); m.figures.push(f); },
      clearFigures: () => { for (const f of m.figures) this.ctx.scene.remove(f.root); m.figures.length = 0; },
    };
    this.active = m;
    m.steps = def.build(m);
    if (def.kind !== 'random') this.banner(def.kind === 'story' ? 'Сюжет' : def.kind === 'race' ? 'Гонка' : 'Подработка', def.title, '', false, 3);
  }

  finish() {
    const m = this.active, def = m.def;
    this.cleanup(m, true);
    this.active = null;
    this.done.add(def.id);
    let sub = `+$${def.reward.toLocaleString('ru-RU')}`;
    if (def.kind === 'race') {
      const t = m.t;
      if (!this.best.race || t < this.best.race) { this.best.race = t; sub += ` · рекорд ${t.toFixed(1)} с`; } else sub += ` · ${t.toFixed(1)} с`;
    }
    this.ctx.money.add(def.reward, def.title);
    this.banner(def.final ? 'Сюжет пройден' : def.title, 'Миссия выполнена', sub, false, 5);
    this.ctx.save();
  }

  fail(reason) {
    const m = this.active;
    if (!m) return;
    this.cleanup(m, false);
    this.active = null;
    if (reason !== null) this.banner(m.def.title, 'Миссия провалена', reason || '', true, 4);
  }

  cleanup(m, success) {
    m.clearFigures();
    for (const f of m.fleeing) { if (f.car.driver === 'npc') f.car.driver = null; f.car.onRam = null; }
    for (const c of m.spawned) {
      if (!c.mission || c === this.ctx.player.vehicle || !this.ctx.cars.includes(c)) { c.mission = false; continue; }
      if (!success) this.ctx.removeCar(c);
    }
    this.target.hide();
    this.el.box.classList.add('hidden');
  }

  banner(top, main, sub, fail, sec) {
    this.el.top.textContent = top; this.el.main.textContent = main; this.el.sub.textContent = sub;
    this.el.banner.classList.toggle('fail', fail);
    this.el.banner.classList.remove('hidden');
    this.bannerTime = sec;
    this.ctx.audio?.jingle(fail ? 'fail' : main === 'Миссия выполнена' ? 'win' : 'start');
  }

  markers() {
    const out = [];
    if (this.active) {
      const p = this.active.hintTarget || this.active.steps[this.active.i]?.target(this.active);
      if (p) out.push({ x: p.x, z: p.z, color: '#ffcc00', r: 7, edge: true });
    } else for (const s of this.starts) if (this.available(s.def)) out.push({ x: s.def.start.x, z: s.def.start.z, color: '#ffcc00', r: 8, label: s.def.label });
    return out;
  }

  // Returns prompt text. eHit: E pressed this frame.
  update(dt, t, eHit) {
    const { player, police, cars, col } = this.ctx;
    if (this.bannerTime > 0 && (this.bannerTime -= dt) <= 0) this.el.banner.classList.add('hidden');
    this.marat?.mixer.update(dt);
    for (const s of this.starts) { s.beacon.group.visible = !this.active && this.available(s.def); s.beacon.update(t); }

    const m = this.active;
    if (!m) {
      // random event: a nearby car gets stolen
      if (police.level === 0 && (this.randomTimer -= dt) <= 0) {
        this.randomTimer = 150 + Math.random() * 120;
        const c = cars.find((c) => c.ai && !c.spec.police && Math.hypot(c.pos.x - player.pos.x, c.pos.z - player.pos.z) > 50 && Math.hypot(c.pos.x - player.pos.x, c.pos.z - player.pos.z) < 140);
        if (c) this.start(MISSIONS.find((d) => d.id === 'thief'), { target: c });
        return '';
      }
      for (const s of this.starts) {
        if (!this.available(s.def) || !s.beacon.inside(player.pos)) continue;
        if (s.def.inCar && !player.vehicle) return `${s.def.title}: нужна машина`;
        if (!s.def.inCar && player.vehicle) continue;
        if (eHit) this.start(s.def);
        return `<b>E</b> — ${s.def.kind === 'story' ? 'миссия' : s.def.kind === 'race' ? 'гонка' : 'работа'}: ${s.def.title}`;
      }
      return '';
    }

    m.t += dt;
    for (const f of m.figures) f.mixer.update(dt);
    for (const f of m.fleeing) {
      const c = f.car;
      if (c.driver !== 'npc' || !cars.includes(c)) continue;
      if (c.hp <= 0) { // driver gives up and runs
        c.driver = null;
        const e = c.exitPoint();
        this.ctx.peds.spawnFleeing(e.x, e.z, c.pos);
        continue;
      }
      f.driver.flee(dt, f.calm ? null : player.pos, col, f.vmax);
    }
    if (m.timeLeft != null && (m.timeLeft -= dt) <= 0) { this.fail('Время вышло'); return ''; }

    // run steps; instant steps chain within one frame
    for (let guard = 0; guard < 8; guard++) {
      const step = m.steps[m.i];
      if (!step) { this.finish(); return ''; }
      const r = step.update(m, dt);
      if (typeof r === 'string' && r.startsWith('fail:')) { this.fail(r.slice(5)); return ''; }
      if (!r) break;
      m.i++; m.hint = null; m.hintTarget = null;
      this.ctx.audio?.blip();
    }
    const step = m.steps[m.i];
    if (!step) { this.finish(); return ''; }

    // HUD + target beacon
    this.el.box.classList.remove('hidden');
    this.el.title.textContent = m.def.title;
    this.el.text.textContent = m.hint || step.text;
    this.el.timer.textContent = m.timeLeft != null ? `${Math.floor(m.timeLeft / 60)}:${String(Math.floor(m.timeLeft % 60)).padStart(2, '0')}` : m.def.kind === 'race' ? `${m.t.toFixed(1)} с` : '';
    const p = m.hintTarget || step.target(m);
    if (p) {
      const r = step.radius || 3;
      this.target.group.scale.set(r, 1, r); this.target.radius = r;
      this.target.set(p.x, groundY(p.x, p.z), p.z); this.target.update(t);
    } else this.target.hide();
    return '';
  }
}
