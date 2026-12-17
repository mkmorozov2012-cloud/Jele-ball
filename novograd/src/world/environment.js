import * as THREE from 'three';
import { Sky } from 'three/addons/objects/Sky.js';
import { HDRLoader } from 'three/addons/loaders/HDRLoader.js';
import { DAY_LENGTH } from '../config.js';

const WEATHERS = ['clear', 'cloudy', 'rain', 'clear', 'cloudy'];
export const WEATHER_NAMES = { clear: 'Ясно', cloudy: 'Облачно', rain: 'Дождь' };

// Day/night cycle, sky, sun shadows, fog and weather.
export class Environment {
  constructor(scene, city) {
    this.scene = scene;
    this.city = city;
    this.time = 10.0; // hours
    this.weather = 'clear';
    this.weatherTimer = 150;
    this.rainAmount = 0; // 0..1, eased
    this.cloud = 0.25;

    this.sky = new Sky();
    this.sky.material.uniforms.showSunDisc.value = 1;
    scene.add(this.sky);
    // Stars: a fixed point cloud on a sphere around the camera, faded in at night.
    const sp = new Float32Array(2400 * 3);
    for (let i = 0; i < 2400; i++) {
      const u = Math.random() * 2 - 1, t = Math.random() * Math.PI * 2, r = Math.sqrt(1 - u * u);
      sp.set([r * Math.cos(t), Math.abs(u) * 0.95 + 0.05, r * Math.sin(t)], i * 3);
    }
    const sg = new THREE.BufferGeometry(); sg.setAttribute('position', new THREE.BufferAttribute(sp, 3));
    this.stars = new THREE.Points(sg, new THREE.PointsMaterial({ color: 0xffffff, size: 1.6, sizeAttenuation: false, transparent: true, opacity: 0, depthWrite: false, fog: false }));
    this.stars.frustumCulled = false;
    this.stars.renderOrder = -1;
    scene.add(this.stars);

    this.sun = new THREE.DirectionalLight(0xffffff, 3);
    this.sun.castShadow = true;
    const sc = this.sun.shadow.camera;
    sc.left = sc.bottom = -110; sc.right = sc.top = 110; sc.near = 1; sc.far = 900;
    this.sun.shadow.bias = -0.0004;
    this.sun.shadow.normalBias = 0.6;
    scene.add(this.sun, this.sun.target);

    this.hemi = new THREE.HemisphereLight(0xbfd8ff, 0x4a4436, 1);
    scene.add(this.hemi);
    scene.fog = new THREE.Fog(0xa9c4dc, 100, 850);

    // Rain: short streaks in a box that follows the camera.
    const N = 9000;
    const pos = new Float32Array(N * 6);
    for (let i = 0; i < N; i++) {
      const x = (Math.random() - 0.5) * 80, y = Math.random() * 40, z = (Math.random() - 0.5) * 80;
      pos.set([x, y, z, x + 0.05, y - 0.7, z], i * 6);
    }
    const g = new THREE.BufferGeometry();
    g.setAttribute('position', new THREE.BufferAttribute(pos, 3));
    this.rain = new THREE.LineSegments(g, new THREE.LineBasicMaterial({ color: 0xaab8c8, transparent: true, opacity: 0.35 }));
    this.rain.frustumCulled = false;
    this.rain.visible = false;
    scene.add(this.rain);
    this._sunDir = new THREE.Vector3();
    this.fogColor = new THREE.Color();
  }

  // Image-based lighting from CC0 HDRIs: day, sunset and night city. Picked by sun height.
  async loadHdris(renderer) {
    const pmrem = new THREE.PMREMGenerator(renderer);
    const loader = new HDRLoader();
    const load = async (n) => { try { const t = await loader.loadAsync(`${import.meta.env.BASE_URL}assets/ph/hdri/${n}.hdr`); const e = pmrem.fromEquirectangular(t).texture; t.dispose(); return e; } catch { return null; } };
    const [day, dusk, night] = await Promise.all(['potsdamer_platz', 'venice_sunset', 'shanghai_bund'].map(load));
    pmrem.dispose();
    if (day && dusk && night) this.hdri = { day, dusk, night };
  }

  get clock() {
    const h = Math.floor(this.time), m = Math.floor((this.time - h) * 60);
    return `${String(h).padStart(2, '0')}:${String(m).padStart(2, '0')}`;
  }

  // 0 in full daylight, 1 at deep night.
  get night() { return this._night ?? 0; }

  update(dt, focus, camera, quality) {
    this.time = (this.time + (dt * 24) / DAY_LENGTH) % 24;
    this.weatherTimer -= dt;
    if (this.weatherTimer <= 0) {
      this.weather = WEATHERS[Math.floor(Math.random() * WEATHERS.length)];
      this.weatherTimer = 120 + Math.random() * 180;
    }
    const rainTarget = this.weather === 'rain' ? 1 : 0;
    const cloudTarget = { clear: 0.2, cloudy: 0.65, rain: 0.95 }[this.weather];
    this.rainAmount += (rainTarget - this.rainAmount) * Math.min(1, dt * 0.25);
    this.cloud += (cloudTarget - this.cloud) * Math.min(1, dt * 0.2);

    // Sun path: rises at 6, sets at 18 (east -> south -> west).
    const a = ((this.time - 6) / 24) * Math.PI * 2;
    const elev = Math.sin(a);
    this._sunDir.set(Math.cos(a), elev, -0.35).normalize();
    const day = THREE.MathUtils.smoothstep(elev, -0.12, 0.25);
    const dusk = Math.max(0, 1 - Math.abs(elev) / 0.25) * (1 - this.cloud * 0.6);
    this._night = 1 - THREE.MathUtils.smoothstep(elev, -0.18, 0.06);
    const overcast = 1 - this.cloud * 0.55;

    const u = this.sky.material.uniforms;
    u.sunPosition.value.copy(this._sunDir);
    u.turbidity.value = 2 + this.cloud * 8;
    u.rayleigh.value = 1 + dusk * 1.5;
    u.cloudCoverage.value = this.cloud;
    u.cloudDensity.value = 0.3 + this.cloud * 0.5;
    u.time.value += dt;
    this.sky.position.copy(camera.position);
    this.sky.scale.setScalar(camera.far * 1.1);
    this.stars.position.copy(camera.position);
    this.stars.scale.setScalar(camera.far * 0.9);
    this.stars.material.opacity = this.night * (1 - this.cloud) * (1 - this.rainAmount) * 0.9;
    this.stars.visible = this.stars.material.opacity > 0.01;

    // The sun light follows the player so the shadow map covers what is on screen.
    const lightDir = elev > 0 ? this._sunDir : this._sunDir.clone().setY(Math.abs(elev) + 0.3).normalize(); // moonlight
    const snap = 4;
    const fx = Math.round(focus.x / snap) * snap, fz = Math.round(focus.z / snap) * snap;
    this.sun.target.position.set(fx, 0, fz);
    this.sun.position.set(fx + lightDir.x * 400, lightDir.y * 400, fz + lightDir.z * 400);
    this.sun.intensity = day * 3.2 * overcast + this._night * 0.25;
    this.sun.color.setHSL(0.09, 0.4 + dusk * 0.5, 0.75 + day * 0.2 - dusk * 0.15);
    if (this._night > 0.5) this.sun.color.set(0x8aa0d0);
    this.sun.castShadow = quality.shadows && (day > 0.05 || this._night > 0.9);
    if (this.hdri) {
      const which = elev > 0.18 ? 'day' : elev > -0.08 ? 'dusk' : 'night';
      this.scene.environment = this.hdri[which];
      this.scene.environmentIntensity = { day: 0.9 * overcast, dusk: 0.7, night: 0.25 }[which];
      this.hemi.intensity = 0.08 + day * 0.3 * overcast;
    } else {
      this.hemi.intensity = 0.25 + day * 0.9 * overcast;
      this.scene.environmentIntensity = 0.15 + day * 0.7;
    }

    // Fog tracks the sky colour at the horizon.
    const dayFog = new THREE.Color(0xb4c8da).lerp(new THREE.Color(0x9aa3ab), this.cloud);
    this.fogColor.set(0x0d1322).lerp(dayFog, day).lerp(new THREE.Color(0xd08a5a), dusk * 0.45);
    this.scene.fog.color.copy(this.fogColor);
    const far = quality.far * (1 - this.rainAmount * 0.45);
    this.scene.fog.far = far;
    this.scene.fog.near = far * 0.15;

    // Night lighting: windows, street lamps, signs. Wet surfaces get glossy in the rain.
    const lights = THREE.MathUtils.smoothstep(this._night, 0.2, 0.7);
    for (const m of this.city.mats.night) m.emissiveIntensity = m === this.city.lampMat ? lights * 6 : lights * 0.85;
    this.city.glowMat.opacity = lights * 0.55;
    for (const m of this.city.mats.wet) m.roughness = 0.9 - this.rainAmount * 0.6;

    this.rain.visible = this.rainAmount > 0.05;
    if (this.rain.visible) {
      this.rain.material.opacity = 0.35 * this.rainAmount;
      this.rain.position.set(camera.position.x, camera.position.y - 15, camera.position.z);
      const p = this.rain.geometry.attributes.position;
      const arr = p.array;
      const fall = dt * 28;
      for (let i = 1; i < arr.length; i += 6) {
        arr[i] -= fall; arr[i + 3] -= fall;
        if (arr[i + 3] < 0) { arr[i] += 40; arr[i + 3] += 40; }
      }
      p.needsUpdate = true;
    }
  }
}
