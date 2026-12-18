import * as THREE from 'three';

const SENS = 0.0022;

// Third/first person camera with mouse orbit, auto-follow behind vehicles and wall avoidance.
export class CameraRig {
  constructor(camera) {
    this.camera = camera;
    this.yaw = 0;
    this.pitch = 0.25;
    this.mode = 'third';
    this.idle = 10; // seconds since last mouse input
    this.dist = 4.5;
    this._target = new THREE.Vector3();
    this._dir = new THREE.Vector3();
  }

  toggle() { this.mode = this.mode === 'third' ? 'first' : 'third'; }

  update(dt, input, player, col) {
    if (input.mouseDX || input.mouseDY) this.idle = 0; else this.idle += dt;
    this.yaw -= input.mouseDX * SENS;
    this.pitch = THREE.MathUtils.clamp(this.pitch + input.mouseDY * SENS, -1.2, 1.3);
    const car = player.vehicle;
    const cam = this.camera;
    // speed feel: wider FOV as the car speeds up
    const k = car ? THREE.MathUtils.clamp(Math.abs(car.speed) / 40, 0, 1) : 0;
    const fov = player.aiming ? 48 : 62 + k * k * 16;
    if (Math.abs(cam.fov - fov) > 0.05) { cam.fov += (fov - cam.fov) * Math.min(1, dt * 3); cam.updateProjectionMatrix(); }
    this.shake = car ? Math.max(0, Math.abs(car.speed) - 28) * 0.0016 : 0;
    player.model.head.visible = !(this.mode === 'first' && !car);

    if (car && this.idle > 1.2 && Math.abs(car.speed) > 2) { // swing back behind the car
      const behind = car.speed >= 0 ? car.heading : car.heading + Math.PI;
      let d = behind - this.yaw;
      d = Math.atan2(Math.sin(d), Math.cos(d));
      this.yaw += d * Math.min(1, dt * 2.5);
      this.pitch += (0.18 - this.pitch) * Math.min(1, dt * 2);
    }

    if (this.mode === 'first') {
      if (car) {
        car.seatWorld(cam.position);
        // Look direction: car heading plus a limited free-look offset.
        const look = car.heading + this._freeLook(car.heading);
        cam.lookAt(cam.position.x + Math.sin(look) * 10, cam.position.y - this.pitch * 6 + 0.6, cam.position.z + Math.cos(look) * 10);
      } else {
        cam.position.set(player.pos.x + Math.sin(player.facing) * 0.12, player.pos.y + player.headHeight, player.pos.z + Math.cos(player.facing) * 0.12);
        this._lookAlong(cam.position);
        player.facing = this.yaw; // body turns with the view in first person
      }
      return;
    }

    const height = car ? car.spec.H + 0.6 : player.headHeight - 0.05;
    const base = car ? car.pos : player.pos;
    this._target.set(base.x, base.y + height, base.z);
    this._aimK = (this._aimK || 0) + ((player.aiming ? 1 : 0) - (this._aimK || 0)) * Math.min(1, dt * 10);
    if (!car) { // over-the-shoulder offset, wider when aiming
      const off = 0.45 + this._aimK * 0.25;
      this._target.x += -Math.cos(this.yaw) * off;
      this._target.z += Math.sin(this.yaw) * off;
    }
    const want = car ? 5.5 + car.spec.L * 0.55 + Math.min(2, Math.abs(car.speed) * 0.04) : 4.2 - this._aimK * 2.2;
    this._dir.set(Math.sin(this.yaw) * Math.cos(this.pitch), -Math.sin(this.pitch), Math.cos(this.yaw) * Math.cos(this.pitch)).negate();
    const hit = col.raycast(this._target, this._dir, want);
    const d = Math.max(0.6, hit - 0.3);
    this.dist = d < this.dist ? d : this.dist + (d - this.dist) * Math.min(1, dt * 4);
    cam.position.copy(this._target).addScaledVector(this._dir, this.dist);
    cam.position.y = Math.max(cam.position.y, base.y + 0.3);
    if (this.shake) { const t = performance.now() * 0.05; cam.position.x += Math.sin(t * 1.7) * this.shake; cam.position.y += Math.sin(t * 2.3) * this.shake; }
    cam.lookAt(this._target);
  }

  _freeLook(heading) {
    let d = this.yaw - heading;
    d = Math.atan2(Math.sin(d), Math.cos(d));
    return THREE.MathUtils.clamp(d, -1.8, 1.8);
  }

  _lookAlong(pos) {
    const c = Math.cos(this.pitch);
    this.camera.lookAt(pos.x + Math.sin(this.yaw) * c, pos.y - Math.sin(this.pitch), pos.z + Math.cos(this.yaw) * c);
  }

  // Yaw used for movement and the minimap (where the camera looks).
  get viewYaw() { return this.yaw; }
}
