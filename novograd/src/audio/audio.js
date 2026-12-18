// All sound is synthesised with WebAudio: no audio files to ship or license.
const clamp = (v, a, b) => Math.max(a, Math.min(b, v));

const STATIONS = [
  { name: 'NOVO FM — синтвейв', bpm: 100, root: 45, scale: [0, 2, 3, 5, 7, 8, 10], prog: [0, 5, 3, 4], kit: 'synth', lead: 'square', pad: true },
  { name: 'Бит 104 — хип-хоп', bpm: 88, root: 41, scale: [0, 3, 5, 7, 10], prog: [0, 0, 3, 2], kit: 'boom', lead: 'triangle', pad: false },
  { name: 'Нева Джаз', bpm: 118, root: 48, scale: [0, 2, 4, 5, 7, 9, 11], prog: [1, 4, 0, 5], kit: 'brush', lead: 'triangle', pad: true, swing: true },
];
const MENU = { bpm: 70, root: 40, scale: [0, 2, 3, 5, 7, 8, 10], prog: [0, 5, 2, 6], kit: null, lead: 'sine', pad: true };
const midi = (n) => 440 * 2 ** ((n - 69) / 12);

export class Audio {
  constructor() {
    this.ctx = null;
    this.volume = 1;
    this.station = -1; // -1 = radio off
    this.stepAcc = 0;
  }

  // Must be called from a user gesture.
  start() {
    if (this.ctx) { this.ctx.resume(); return; }
    const AC = window.AudioContext || window.webkitAudioContext;
    if (!AC) return;
    const c = (this.ctx = new AC());
    this.master = c.createGain(); this.master.gain.value = this.volume; this.master.connect(c.destination);
    const comp = c.createDynamicsCompressor(); comp.connect(this.master);
    this.sfx = c.createGain(); this.sfx.connect(comp);
    this.music = c.createGain(); this.music.gain.value = 0; this.music.connect(comp);
    this.musicFilter = c.createBiquadFilter(); this.musicFilter.type = 'lowpass'; this.musicFilter.frequency.value = 20000; this.musicFilter.connect(this.music);
    this.noise = c.createBuffer(1, c.sampleRate * 2, c.sampleRate);
    const d = this.noise.getChannelData(0);
    let b = 0;
    for (let i = 0; i < d.length; i++) d[i] = Math.random() * 2 - 1;
    this.brown = c.createBuffer(1, c.sampleRate * 2, c.sampleRate);
    const bd = this.brown.getChannelData(0);
    for (let i = 0; i < bd.length; i++) { b = (b + 0.02 * (Math.random() * 2 - 1)) / 1.02; bd[i] = b * 3.5; }

    // Engine: two detuned saws through a waveshaper and a throttle-driven low-pass.
    this.eng = { g: c.createGain(), f: c.createBiquadFilter(), o1: c.createOscillator(), o2: c.createOscillator(), sub: c.createOscillator() };
    const e = this.eng;
    e.o1.type = 'sawtooth'; e.o2.type = 'sawtooth'; e.sub.type = 'sine';
    const shaper = c.createWaveShaper();
    const curve = new Float32Array(256); for (let i = 0; i < 256; i++) { const x = i / 128 - 1; curve[i] = Math.tanh(x * 2.5); }
    shaper.curve = curve;
    e.f.type = 'lowpass'; e.f.Q.value = 2;
    for (const o of [e.o1, e.o2, e.sub]) { o.connect(shaper); o.start(); }
    shaper.connect(e.f); e.f.connect(e.g); e.g.gain.value = 0; e.g.connect(this.sfx);
    // Loops: city rumble, rain, wind, tyre screech.
    this.city = this.loop(this.brown, 'lowpass', 500, 0);
    this.rain = this.loop(this.noise, 'highpass', 1800, 0);
    this.wind = this.loop(this.noise, 'bandpass', 600, 0);
    this.screech = this.loop(this.noise, 'bandpass', 2600, 0, 6);
    // Siren: one oscillator swept up and down.
    this.siren = { o: c.createOscillator(), g: c.createGain() };
    this.siren.o.type = 'square'; this.siren.o.start();
    const sf = c.createBiquadFilter(); sf.type = 'lowpass'; sf.frequency.value = 2500;
    this.siren.o.connect(sf); sf.connect(this.siren.g); this.siren.g.gain.value = 0; this.siren.g.connect(this.sfx);

    this.nextNote = c.currentTime + 0.1; this.step = 0; this.bar = 0;
    setInterval(() => this.schedule(), 25);
  }

  loop(buf, type, freq, gain, q = 1) {
    const c = this.ctx, s = c.createBufferSource(), f = c.createBiquadFilter(), g = c.createGain();
    s.buffer = buf; s.loop = true; s.loopStart = Math.random(); f.type = type; f.frequency.value = freq; f.Q.value = q; g.gain.value = gain;
    s.connect(f); f.connect(g); g.connect(this.sfx); s.start();
    return { g, f };
  }

  setVolume(v) { this.volume = v; if (this.master) this.master.gain.value = v; }

  // ---- one-shots ----
  burst(dur, type, freq, gain, when = 0, q = 1, dest = this.sfx) {
    const c = this.ctx; if (!c) return;
    const t = c.currentTime + when, s = c.createBufferSource(), f = c.createBiquadFilter(), g = c.createGain();
    s.buffer = this.noise; f.type = type; f.frequency.value = freq; f.Q.value = q;
    g.gain.setValueAtTime(gain, t); g.gain.exponentialRampToValueAtTime(0.001, t + dur);
    s.connect(f); f.connect(g); g.connect(dest); s.start(t, Math.random()); s.stop(t + dur + 0.05);
  }
  tone(freq, dur, type = 'sine', gain = 0.2, when = 0, dest = this.sfx, glide = 0) {
    const c = this.ctx; if (!c) return;
    const t = c.currentTime + when, o = c.createOscillator(), g = c.createGain();
    o.type = type; o.frequency.setValueAtTime(freq, t);
    if (glide) o.frequency.exponentialRampToValueAtTime(glide, t + dur);
    g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(gain, t + 0.01); g.gain.exponentialRampToValueAtTime(0.0001, t + dur);
    o.connect(g); g.connect(dest); o.start(t); o.stop(t + dur + 0.05);
  }
  footstep(run) { this.burst(0.07, 'lowpass', run ? 900 : 650, run ? 0.35 : 0.22); this.tone(70, 0.06, 'sine', 0.12); }
  impact(v) {
    const k = clamp(v / 15, 0.15, 1);
    this.burst(0.35 * k + 0.1, 'lowpass', 700, 0.9 * k);
    this.tone(55, 0.25, 'sine', 0.6 * k, 0, this.sfx, 35);
    this.burst(0.5 * k, 'bandpass', 3200, 0.35 * k, 0.01, 4); // metal
    if (v > 12) this.burst(0.6, 'highpass', 5000, 0.25, 0.05); // glass
  }
  shot(kind = 'pistol', dist = 0) { // gunshot: crack + body, quieter with distance
    const k = 1 / (1 + dist / 25), big = kind === 'shotgun' || kind === 'rifle';
    this.burst(big ? 0.35 : 0.22, 'lowpass', big ? 900 : 1400, 1.1 * k);
    this.burst(0.05, 'highpass', 3000, 0.7 * k);
    this.tone(big ? 70 : 110, 0.12, 'sine', 0.5 * k, 0, this.sfx, 40);
  }
  click() { this.burst(0.03, 'highpass', 4000, 0.25); }
  boom() { this.burst(1.6, 'lowpass', 300, 1.2); this.tone(40, 1.2, 'sine', 0.9, 0, this.sfx, 25); this.burst(0.8, 'bandpass', 1200, 0.4, 0.05, 0.8); }
  cash() { this.tone(1318, 0.12, 'triangle', 0.15); this.tone(1760, 0.2, 'triangle', 0.15, 0.08); }
  blip() { this.tone(880, 0.1, 'sine', 0.15); this.tone(1320, 0.14, 'sine', 0.12, 0.07); }
  door() { this.burst(0.12, 'lowpass', 400, 0.5); this.tone(90, 0.1, 'sine', 0.2); }
  jingle(kind) {
    const seq = kind === 'win' ? [60, 64, 67, 72, 76] : kind === 'fail' ? [64, 60, 57, 52] : [57, 64, 69];
    seq.forEach((n, i) => { this.tone(midi(n), 0.4, 'triangle', 0.18, i * 0.12); this.tone(midi(n - 12), 0.4, 'sawtooth', 0.05, i * 0.12); });
  }
  radioNext() {
    this.station = this.station + 1 >= STATIONS.length ? -1 : this.station + 1;
    this.burst(0.25, 'bandpass', 2000, 0.2, 0, 0.7); // dial static
    return this.station < 0 ? 'Радио выключено' : STATIONS[this.station].name;
  }

  // ---- generative music ----
  get song() {
    if (this.mode === 'menu') return MENU;
    return this.mode === 'car' && this.station >= 0 ? STATIONS[this.station] : null;
  }
  schedule() {
    const c = this.ctx, song = this.song;
    if (!c) return;
    if (!song) { this.nextNote = c.currentTime + 0.05; return; }
    if (song !== this._song) { this._song = song; this.step = 0; this.bar = 0; this.nextNote = c.currentTime + 0.05; }
    const sixteenth = 60 / song.bpm / 4;
    while (this.nextNote < c.currentTime + 0.15) {
      const when = this.nextNote - c.currentTime;
      const swing = song.swing && this.step % 2 ? sixteenth * 0.33 : 0;
      this.playStep(song, this.step, Math.max(0, when + swing));
      this.nextNote += sixteenth;
      if (++this.step === 16) { this.step = 0; this.bar++; }
    }
  }
  playStep(s, st, w) {
    const deg = s.prog[this.bar % s.prog.length], sc = s.scale;
    const note = (d, oct = 0) => s.root + sc[((d % sc.length) + sc.length) % sc.length] + 12 * (oct + Math.floor(d / sc.length));
    const out = this.musicFilter;
    // drums
    if (s.kit === 'synth') {
      if (st % 4 === 0) this.kick(w, out);
      if (st === 4 || st === 12) this.burst(0.18, 'highpass', 1800, 0.35, w, 1, out);
      if (st % 2 === 0) this.burst(0.03, 'highpass', 8000, 0.12, w, 1, out);
    } else if (s.kit === 'boom') {
      if (st === 0 || st === 7 || st === 10) this.kick(w, out);
      if (st === 4 || st === 12) { this.burst(0.2, 'bandpass', 1400, 0.6, w, 0.8, out); this.tone(190, 0.08, 'triangle', 0.15, w, out); }
      if (st % 2 === 0 || st === 15) this.burst(0.025, 'highpass', 9000, 0.1, w, 1, out);
    } else if (s.kit === 'brush') {
      if (st % 4 === 0) this.burst(0.18, 'bandpass', 4000, 0.06, w, 0.5, out);
      if (st === 0 || st === 8) this.tone(60, 0.25, 'sine', 0.25, w, out, 40);
      if (st % 4 === 2) this.burst(0.05, 'highpass', 7000, 0.08, w, 1, out);
    }
    // bass
    if (st === 0 || st === 8 || (s.kit === 'boom' && st === 11) || (s.swing && st % 4 === 0)) {
      const n = s.swing ? note(deg + [0, 2, 4, 2][st / 4 | 0], -1) : note(deg, -1);
      this.tone(midi(n), s.swing ? 0.3 : 0.45, s.swing ? 'triangle' : 'sawtooth', 0.16, w, out);
    }
    // pad / chords on the bar
    if (s.pad && st === 0) for (const k of [0, 2, 4]) this.tone(midi(note(deg + k, 1)), (60 / s.bpm) * 3.6, 'sawtooth', s === MENU ? 0.035 : 0.025, w, out);
    // lead arpeggio
    if (s.lead && (st % 2 === 0 ? Math.random() < 0.55 : Math.random() < 0.12)) {
      const k = [0, 2, 4, 7][Math.floor(Math.random() * 4)];
      this.tone(midi(note(deg + k, 2)), s === MENU ? 0.9 : 0.18, s.lead, s === MENU ? 0.035 : 0.05, w, out);
    }
  }
  kick(w, out) { this.tone(150, 0.3, 'sine', 0.6, w, out, 42); }

  // ---- per-frame ----
  // s: { mode: 'menu'|'foot'|'car'|'paused', car, throttle, night, rain, inside, sirenDist, slip }
  update(dt, s) {
    const c = this.ctx;
    if (!c) return;
    const t = c.currentTime, ramp = (p, v, k = 0.08) => p.setTargetAtTime(v, t, k);
    this.mode = s.mode;
    const paused = s.mode === 'paused' || s.mode === 'menu';
    ramp(this.music.gain, s.mode === 'menu' ? 0.7 : s.mode === 'car' ? 0.55 : 0, 0.3);
    ramp(this.sfx.gain, paused ? 0 : 1, 0.2);
    // engine
    const car = s.car, e = this.eng;
    if (car) {
      const sp = Math.abs(car.speed), frac = clamp(sp / car.spec.maxSpeed, 0, 1);
      const gear = Math.min(4, Math.floor(frac * 5)), inGear = frac * 5 - gear;
      const rpm = 850 + (gear === 0 ? frac * 5 : 0.35 + inGear * 0.65) * 5200 * (0.85 + s.throttle * 0.15);
      const base = (rpm / 60) * (car.spec.style === 'hyper' || car.spec.style === 'sport' ? 2.5 : car.spec.style === 'muscle' ? 1.5 : 2);
      ramp(e.o1.frequency, base, 0.05); ramp(e.o2.frequency, base * 1.007, 0.05); ramp(e.sub.frequency, base / 2, 0.05);
      ramp(e.f.frequency, 300 + s.throttle * 1600 + frac * 900, 0.05);
      ramp(e.g.gain, 0.09 + s.throttle * 0.1, 0.1);
      ramp(this.wind.g.gain, frac * 0.12, 0.2);
      ramp(this.screech.g.gain, clamp((s.slip - 3) / 8, 0, 1) * 0.25, 0.05);
      ramp(this.musicFilter.frequency, 20000, 0.2);
    } else {
      ramp(e.g.gain, 0, 0.15); ramp(this.wind.g.gain, 0, 0.2); ramp(this.screech.g.gain, 0, 0.05);
    }
    // ambience: quieter at night and inside a car
    const muffle = car ? 0.5 : 1;
    ramp(this.city.g.gain, (0.35 - s.night * 0.18) * muffle, 0.5);
    ramp(this.city.f.frequency, car ? 300 : 500, 0.5);
    ramp(this.rain.g.gain, s.rain * 0.22 * muffle, 0.5);
    // siren: wail sweep, louder when close
    if (s.sirenDist < 300) {
      const ph = (t % 3.2) / 3.2, f = 650 + 650 * (ph < 0.5 ? ph * 2 : 2 - ph * 2);
      ramp(this.siren.o.frequency, f, 0.03);
      ramp(this.siren.g.gain, 0.12 / (1 + s.sirenDist / 25), 0.1);
    } else ramp(this.siren.g.gain, 0, 0.2);
  }
}
