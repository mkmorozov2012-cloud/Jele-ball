// Keyboard + pointer-lock mouse state. `pressed` holds keys that went down this frame.
export class Input {
  constructor(canvas) {
    this.down = new Set();
    this.pressed = new Set();
    this.mouseDX = 0;
    this.mouseDY = 0;
    this.canvas = canvas;
    this.mouse = [false, false, false];   // held buttons (only while the pointer is locked)
    this.clicks = new Set();               // buttons pressed this frame
    this.wheel = 0;
    addEventListener('mousedown', (e) => { if (!this.locked) return; this.mouse[e.button] = true; this.clicks.add(e.button); });
    addEventListener('mouseup', (e) => { this.mouse[e.button] = false; });
    addEventListener('wheel', (e) => { if (this.locked) this.wheel += Math.sign(e.deltaY); }, { passive: true });
    addEventListener('keydown', (e) => {
      if (e.code === 'Space' || e.code.startsWith('Arrow')) e.preventDefault();
      if (!this.down.has(e.code)) this.pressed.add(e.code);
      this.down.add(e.code);
    });
    addEventListener('keyup', (e) => this.down.delete(e.code));
    addEventListener('blur', () => { this.down.clear(); this.mouse = [false, false, false]; });
    addEventListener('mousemove', (e) => {
      if (!this.locked) return;
      this.mouseDX += e.movementX;
      this.mouseDY += e.movementY;
    });
  }
  get locked() { return document.pointerLockElement === this.canvas; }
  lock() { this.canvas.requestPointerLock?.()?.catch?.(() => {}); }
  key(code) { return this.down.has(code); }
  hit(code) { return this.pressed.has(code); }
  axis(neg, pos) { return (this.key(pos) ? 1 : 0) - (this.key(neg) ? 1 : 0); }
  endFrame() { this.pressed.clear(); this.clicks.clear(); this.wheel = 0; this.mouseDX = 0; this.mouseDY = 0; }
}
