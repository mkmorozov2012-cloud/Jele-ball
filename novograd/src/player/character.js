import * as THREE from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { clone as cloneSkinned } from 'three/addons/utils/SkeletonUtils.js';

// People from tools/blender/make_humans.py (MakeHuman CC0 base mesh): one rig, body types as morph targets
// (M1..M6 male, F1..F5 female), two hair styles. Falls back to the older hero.glb.
let src = null;
export async function loadCharacter() {
  const L = new GLTFLoader(), base = import.meta.env.BASE_URL;
  try { src = await L.loadAsync(`${base}assets/characters/people.glb`); } catch {
    try { src = await L.loadAsync(`${base}assets/characters/hero.glb`); } catch { src = null; }
  }
  return !!src;
}
export const BODIES = ['M1', 'M2', 'M3', 'M4', 'M5', 'M6', 'F1', 'F2', 'F3', 'F4', 'F5'];

// Body type (morph target) and hair style of a character.
export function setBody(root, body = 'M1', longHair = body[0] === 'F') {
  root.traverse((o) => {
    if (!o.isMesh) return;
    if (o.name.startsWith('HairLong')) o.visible = longHair;
    else if (o.name.startsWith('HairShort')) o.visible = !longHair;
    const d = o.morphTargetDictionary;
    if (d) o.morphTargetInfluences.fill(0), d[body] !== undefined && (o.morphTargetInfluences[d[body]] = 1);
  });
}
export const characterReady = () => !!src;

// colors: optional { Jacket, Shirt, Pants, Hair, Skin, Shoes } overrides (pedestrian variety).
export function createCharacter(colors = null, body = 'M1', longHair) {
  const root = cloneSkinned(src.scene);
  root.traverse((o) => {
    if (!o.isMesh) return;
    o.castShadow = true; o.receiveShadow = true; o.frustumCulled = false; // skinned bounds don't follow the pose
    const c = colors?.[o.material.name];
    if (c) { o.material = o.material.clone(); o.material.color.set(c); o.userData.ownMat = true; }
  });
  setBody(root, body, longHair);
  // first-person view hides the head; the new model has head, hands and hair as separate meshes
  const old = root.getObjectByName('Head');
  const headParts = [];
  root.traverse((o) => { if (o.isMesh && /^(Body|Eyes|Hair)/.test(o.name)) headParts.push(o); });
  const hairVis = new Map();
  const head = old || {
    _v: true,
    get visible() { return this._v; },
    set visible(v) {
      if (v === this._v) return; this._v = v;
      for (const o of headParts) {
        if (!v) { hairVis.set(o, o.visible); o.visible = false; } else o.visible = hairVis.get(o) ?? true;
      }
    },
  };
  const mixer = new THREE.AnimationMixer(root);
  const actions = {};
  for (const clip of src.animations) actions[clip.name] = mixer.clipAction(clip);
  let current = null;
  const play = (name, fade = 0.2) => {
    const next = actions[name];
    if (!next || next === current) return next;
    next.reset().play();
    if (current) current.crossFadeTo(next, fade, false);
    current = next;
    return next;
  };
  const stop = () => { mixer.stopAllAction(); current = null; };
  return { root, mixer, actions, play, stop, head };
}

// Recolour a character's clothing in place (materials are cloned once per character).
export function applyOutfit(root, colors) {
  root.traverse((o) => {
    if (!o.isMesh || !colors[o.material.name]) return;
    if (!o.userData.ownMat) { o.material = o.material.clone(); o.userData.ownMat = true; }
    o.material.color.set(colors[o.material.name]);
  });
}
