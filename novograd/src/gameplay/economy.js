import { CAR_TYPES } from '../vehicles/carModels.js';
import { applyOutfit } from '../player/character.js';
import { groundY } from '../world/city.js';
import { Beacon } from './beacons.js';
import { DEALER, TAILOR, PROPERTIES, lane } from './places.js';

export const OUTFITS = [
  { id: 'basic', name: 'Повседневный', info: 'Тёмная куртка, красная футболка', price: 0, colors: { Jacket: '#2b2f36', Shirt: '#9e2a2b', Pants: '#34495e', Shoes: '#151515' } },
  { id: 'work', name: 'Рабочий', info: 'Оранжевая спецовка', price: 250, colors: { Jacket: '#d35400', Shirt: '#555', Pants: '#2c3e50', Shoes: '#5a3a22' } },
  { id: 'sport', name: 'Спортивный', info: 'Олимпийка и белые кроссовки', price: 600, colors: { Jacket: '#1f4fa8', Shirt: '#eee', Pants: '#222', Shoes: '#f2f2f2' } },
  { id: 'biker', name: 'Байкер', info: 'Кожа и тяжёлые ботинки', price: 1400, colors: { Jacket: '#151515', Shirt: '#333', Pants: '#1d2a3a', Shoes: '#111' } },
  { id: 'business', name: 'Деловой', info: 'Серый костюм, белая рубашка', price: 3500, colors: { Jacket: '#5d6166', Shirt: '#f4f4f4', Pants: '#4d5156', Shoes: '#2a1a10' } },
  { id: 'club', name: 'Ночной клуб', info: 'Бордовый пиджак, чёрная рубашка', price: 6000, colors: { Jacket: '#6d1a2a', Shirt: '#0d0d0d', Pants: '#151515', Shoes: '#111' } },
];
const FENCE = { name: 'Скупка «Гараж 13»', pos: lane(2, 7, 's', 0.5) };
const fenceOffer = (car) => Math.round((CAR_TYPES[car.type].price || 0) * 0.12 / 10) * 10;

// Shops, properties, garages and the stolen-car fence. ctx: { scene, player, cars, spawnCar, hud, shop, env, money, police, save }
export class Economy {
  constructor(ctx) {
    this.ctx = ctx;
    this.props = new Set();
    this.outfits = new Set(['basic']);
    this.outfit = 'basic';
    this.sold = new Set(); // car ids already sold (one fence sale per car)
    const at = (b, p, r = 0) => b.set(p.x, groundY(p.x, p.z) + r, p.z);
    this.bDealer = at(new Beacon(ctx.scene, '#3fa9ff'), DEALER.pos);
    this.bTailor = at(new Beacon(ctx.scene, '#c77dff'), TAILOR.pos);
    this.bFence = at(new Beacon(ctx.scene, '#ff9f1c', 3.5, 1.5), FENCE.pos);
    this.bProps = PROPERTIES.map((p) => at(new Beacon(ctx.scene, '#4cd964'), p.pos));
    this.bGarages = PROPERTIES.map((p) => at(new Beacon(ctx.scene, '#ff9f1c', 3.5, 1.5), p.garage));
    this._lastTime = ctx.env.time;
  }

  // --- persistence ---
  serialize() {
    const cars = this.ctx.cars.filter((c) => c.owned).map((c) => ({ type: c.type, color: c.color, x: c.pos.x, z: c.pos.z, h: c.heading }));
    return { props: [...this.props], outfits: [...this.outfits], outfit: this.outfit, cars };
  }
  load(d = {}) {
    this.props = new Set(d.props || []);
    this.outfits = new Set(d.outfits || ['basic']);
    this.setOutfit(d.outfit || 'basic');
    for (const c of this.ctx.cars.filter((c) => c.owned && c !== this.ctx.player.vehicle)) this.ctx.removeCar(c);
    for (const c of d.cars || []) {
      if (!CAR_TYPES[c.type]) continue;
      const car = this.ctx.spawnCar(c.type, c.x, c.z, c.h, c.color);
      car.owned = true;
    }
  }

  setOutfit(id) {
    const o = OUTFITS.find((x) => x.id === id) || OUTFITS[0];
    this.outfit = o.id;
    if (this.ctx.player.rig) applyOutfit(this.ctx.player.mesh, o.colors);
  }

  nearestHome(p) {
    let best = null, bd = Infinity;
    for (const pr of PROPERTIES) {
      if (!this.props.has(pr.id)) continue;
      const d = Math.hypot(pr.pos.x - p.x, pr.pos.z - p.z);
      if (d < bd) { bd = d; best = pr; }
    }
    return best;
  }

  markers() {
    const m = [
      { x: DEALER.pos.x, z: DEALER.pos.z, color: '#3fa9ff', r: 8, label: '$', edge: false },
      { x: TAILOR.pos.x, z: TAILOR.pos.z, color: '#c77dff', r: 8, label: 'О' },
      { x: FENCE.pos.x, z: FENCE.pos.z, color: '#ff9f1c', r: 8, label: 'С' },
    ];
    for (const p of PROPERTIES) m.push({ x: p.pos.x, z: p.pos.z, color: this.props.has(p.id) ? '#4cd964' : '#ddd', r: 8, label: 'Д' });
    return m;
  }

  // Called every frame while playing. Returns prompt text ('' if nothing to do here).
  update(dt, t, eHit) {
    const { player, env, hud } = this.ctx;
    for (const b of [this.bDealer, this.bTailor, this.bFence, ...this.bProps, ...this.bGarages]) b.update(t);
    PROPERTIES.forEach((p, i) => {
      const own = this.props.has(p.id);
      this.bProps[i].ring.material.color.set(own ? '#4cd964' : '#ffffff');
      this.bGarages[i].group.visible = own;
    });
    // daily income at 08:00
    if (this._lastTime < 8 && env.time >= 8) this.payIncome();
    this._lastTime = env.time;

    const car = player.vehicle, pos = player.pos;
    if (!car) {
      if (this.bDealer.inside(pos)) { if (eHit) this.openDealer(); return '<b>E</b> — автосалон'; }
      if (this.bTailor.inside(pos)) { if (eHit) this.openTailor(); return '<b>E</b> — ателье'; }
      for (let i = 0; i < PROPERTIES.length; i++) if (this.bProps[i].inside(pos)) { if (eHit) this.openProperty(PROPERTIES[i]); return `<b>E</b> — ${PROPERTIES[i].name}`; }
      return '';
    }
    if (Math.abs(car.speed) > 2) return '';
    if (this.bFence.inside(pos)) {
      const price = fenceOffer(car);
      const bad = car.health < 25 ? 'Эта развалина никому не нужна' : car.owned ? 'Свою машину скупка не берёт' : car.spec.police ? 'Полицейские машины здесь не берут' : this.sold.has(car.id) ? 'Эту машину уже предлагали' : this.ctx.police.level > 0 ? 'Сначала оторвитесь от полиции' : '';
      if (eHit) {
        if (bad) hud.toast(bad, 2.5);
        else { this.sold.add(car.id); this.ctx.money.add(price, 'Продажа машины'); this.ctx.dropCar(car); this.ctx.removeCar(car); }
      }
      return bad ? bad : `<b>E</b> — продать ${car.spec.name} за $${price}`;
    }
    for (let i = 0; i < PROPERTIES.length; i++) {
      if (!this.props.has(PROPERTIES[i].id) || !this.bGarages[i].inside(pos)) continue;
      if (eHit) this.storeCar(car, PROPERTIES[i]);
      return `<b>E</b> — поставить в гараж (${PROPERTIES[i].name})`;
    }
    return '';
  }

  storeCar(car, prop) {
    const { hud, police } = this.ctx;
    if (police.level > 0) { hud.toast('Нельзя заехать в гараж в розыске', 2.5); return; }
    if (car.spec.police) { hud.toast('Полицейскую машину лучше не прятать дома', 2.5); return; }
    const here = this.ctx.cars.filter((c) => c.owned && c !== car && Math.hypot(c.pos.x - prop.garage.x, c.pos.z - prop.garage.z) < 6 + prop.slots * 7);
    if (here.length >= prop.slots) { hud.toast(`Гараж полон (${prop.slots} мест)`, 2.5); return; }
    car.owned = true;
    car.health = 100; // the garage fixes the engine
    // park in the next free slot along the kerb
    const fx = Math.sin(prop.garage.h), fz = Math.cos(prop.garage.h);
    const slot = here.length;
    this.ctx.dropCar(car);
    car.pos.set(prop.garage.x - fx * slot * 7, 0, prop.garage.z - fz * slot * 7);
    car.heading = prop.garage.h; car.vel.set(0, 0); car.sync();
    this.ctx.save();
    hud.toast(`${car.spec.name} в гараже. Игра сохранена.`, 3);
  }

  payIncome() {
    const sum = PROPERTIES.filter((p) => this.props.has(p.id)).reduce((a, p) => a + (p.income || 0), 0);
    if (sum) this.ctx.money.add(sum, 'Доход с недвижимости');
  }

  // --- menus ---
  openDealer() {
    const { shop, money } = this.ctx;
    const items = Object.entries(CAR_TYPES).filter(([, s]) => s.price).sort((a, b) => a[1].price - b[1].price).map(([key, s]) => ({
      name: s.name,
      info: `макс. ${Math.round(s.maxSpeed * 3.6)} км/ч · разгон ${s.accel} · сцепление ${s.grip}`,
      price: s.price, disabled: money.get() < s.price,
      action: () => this.buyCar(key),
    }));
    shop.show(DEALER.name, `Наличные: $${money.get().toLocaleString('ru-RU')}. Машина будет ждать у входа.`, items);
  }
  buyCar(key) {
    const { money, spawnCar, cars, hud, shop } = this.ctx;
    const s = CAR_TYPES[key];
    if (money.get() < s.price) return;
    money.add(-s.price, 'Покупка');
    const p = DEALER.car;
    let k = 0;
    while (k < 6 && cars.some((c) => Math.hypot(c.pos.x - p.x, c.pos.z - (p.z + k * 7)) < 4)) k++;
    const car = spawnCar(key, p.x, p.z + k * 7, p.h, s.colors[0]);
    car.owned = true;
    shop.close();
    hud.toast(`Куплено: <b>${s.name}</b>. Машина у входа в салон.`, 4);
    this.ctx.save();
  }

  openTailor() {
    const { shop, money } = this.ctx;
    const items = OUTFITS.map((o) => {
      const own = this.outfits.has(o.id);
      return {
        name: o.name, info: o.info, price: own ? null : o.price,
        label: this.outfit === o.id ? 'Надето' : own ? 'Надеть' : 'Купить',
        disabled: this.outfit === o.id || (!own && money.get() < o.price),
        action: () => {
          if (!own) { money.add(-o.price, 'Одежда'); this.outfits.add(o.id); }
          this.setOutfit(o.id);
          this.openTailor();
        },
      };
    });
    shop.show(TAILOR.name, 'Одежда меняется сразу.', items);
  }

  openProperty(p) {
    const { shop, money, env, hud, player, police } = this.ctx;
    if (!this.props.has(p.id)) {
      shop.show(p.name, `Убежище: сохранение, сон, гараж на ${p.slots} маш.${p.income ? `, доход $${p.income} в день` : ''}.`, [{
        name: 'Купить недвижимость', info: 'Станет точкой возрождения', price: p.price, disabled: money.get() < p.price,
        action: () => { money.add(-p.price, 'Недвижимость'); this.props.add(p.id); this.ctx.save(); shop.close(); hud.toast(`Теперь это ваш дом: <b>${p.name}</b>`, 4); },
      }]);
      return;
    }
    shop.show(p.name, 'Ваше убежище', [
      { name: 'Сохранить игру', info: 'Запись прогресса', label: 'Сохранить', action: () => { this.ctx.save(); shop.close(); hud.toast('Игра сохранена', 2); } },
      { name: 'Поспать до 08:00', info: 'Полное здоровье, новый день', label: 'Спать', disabled: police.level > 0,
        action: () => { env.time = 8; this._lastTime = 8; player.health = 100; this.payIncome(); this.ctx.save(); shop.close(); hud.toast('Утро. Игра сохранена.', 3); } },
    ]);
  }
}
