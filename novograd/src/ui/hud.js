const $ = (id) => document.getElementById(id);
const QUALITY_NAMES = { low: 'Низкая', medium: 'Средняя', high: 'Высокая' };

export class Hud {
  constructor() {
    this.el = { hud: $('hud'), money: $('money'), delta: $('moneyDelta'), clock: $('clock'), weather: $('weather'), health: $('health'),
      speedo: $('speedo'), carhp: $('carhp').firstElementChild, speed: $('speed'), carname: $('carname'), prompt: $('prompt'), toast: $('toast'), district: $('district'),
      menu: $('menu'), menuMain: $('menuMain'), menuControls: $('menuControls'), note: $('menuNote'), sub: $('menuSub'),
      play: $('playBtn'), load: $('loadBtn'), quality: $('qualityBtn'), volume: $('volumeBtn'), dead: $('dead'), deadFee: $('deadFee'), deadTitle: $('deadTitle'), deadWho: $('deadWho'), wanted: $('wanted') };
    this._stars = $('wanted').children;
    this._money = null;
    this._deltaTimer = 0;
    this._toastTimer = 0;
  }

  // handlers: { play, save, load, quality, newgame }
  bindMenu(handlers) {
    this.el.menu.addEventListener('click', (e) => {
      const act = e.target.dataset?.act;
      if (!act) return;
      if (act === 'controls') { this.el.menuMain.classList.add('hidden'); this.el.menuControls.classList.remove('hidden'); return; }
      if (act === 'back') { this.el.menuControls.classList.add('hidden'); this.el.menuMain.classList.remove('hidden'); return; }
      handlers[act]?.();
    });
  }

  showMenu(inGame, canLoad) {
    this.el.menu.classList.remove('hidden');
    this.el.hud.classList.toggle('hidden', !inGame);
    this.el.play.textContent = inGame ? 'Продолжить' : 'Играть';
    this.el.sub.textContent = inGame ? 'Пауза' : 'Открытый город. Версия 0.1';
    for (const b of this.el.menu.querySelectorAll('.ingame')) b.classList.toggle('hidden', !inGame);
    this.el.load.disabled = !canLoad;
    this.el.note.textContent = '';
  }

  hideMenu() { this.el.menu.classList.add('hidden'); this.el.hud.classList.remove('hidden'); }
  note(text) { this.el.note.textContent = text; }
  setVolume(v) { this.el.volume.textContent = 'Звук: ' + Math.round(v * 100) + '%'; }
  setQuality(q) { this.el.quality.textContent = 'Графика: ' + QUALITY_NAMES[q]; }

  toast(text, seconds = 4) { this.el.toast.innerHTML = text; this.el.toast.classList.remove('hidden'); this._toastTimer = seconds; }
  showDead(fee, on, busted = false) {
    this.el.deadFee.textContent = fee;
    this.el.deadTitle.textContent = busted ? 'АРЕСТОВАН' : 'ВЫ ПОГИБЛИ';
    this.el.deadWho.textContent = busted ? 'Залог и штраф:' : 'Больница взяла';
    this.el.dead.classList.toggle('busted', busted);
    this.el.dead.classList.toggle('hidden', !on);
  }

  update(dt, s) {
    if (this._money !== s.money) {
      if (this._money !== null && s.money !== this._money) {
        const d = s.money - this._money;
        this.el.delta.textContent = (d > 0 ? '+$' : '-$') + Math.abs(d).toLocaleString('ru-RU');
        this.el.delta.style.color = d > 0 ? '#b6ffb8' : '#ff9a8a';
        this.el.delta.style.opacity = 1; this._deltaTimer = 2.5;
      }
      this._money = s.money;
      this.el.money.textContent = '$' + s.money.toLocaleString('ru-RU');
    }
    if ((this._deltaTimer -= dt) <= 0) this.el.delta.style.opacity = 0;
    if (this._toastTimer > 0 && (this._toastTimer -= dt) <= 0) this.el.toast.classList.add('hidden');
    this.el.clock.textContent = s.clock;
    for (let i = 0; i < 5; i++) this._stars[i].classList.toggle('on', i < s.wanted);
    this.el.wanted.classList.toggle('flash', s.wanted > 0 && !s.seen);
    this.el.weather.textContent = s.weather;
    this.el.district.textContent = s.district;
    this.el.health.style.width = Math.max(0, s.health) + '%';
    this.el.health.style.background = s.health < 30 ? '#d64541' : '';
    this.el.speedo.classList.toggle('hidden', !s.car);
    if (s.car) { this.el.speed.textContent = Math.round(Math.abs(s.car.speed) * 3.6); this.el.carname.textContent = s.car.spec.name; this.el.carhp.style.width = s.car.health + '%'; this.el.carhp.style.background = s.car.health < 25 ? '#e04030' : '#f0a030'; }
    this.el.prompt.classList.toggle('hidden', !s.prompt);
    if (s.prompt) this.el.prompt.innerHTML = s.prompt;
  }
}
