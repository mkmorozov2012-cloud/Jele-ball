import * as THREE from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { clone as cloneSkinned } from 'three/addons/utils/SkeletonUtils.js';

// Rigged character from tools/blender/make_character.py, shared by the player and pedestrians.
let src = null;
export async function loadCharacter() {
  try { src = await new GLTFLoader().loadAsync(`${import.meta.env.BASE_URL}assets/characters/hero.glb`); } catch { src = null; }
  return !!src;
}
export const characterReady = () => !!src;

// colors: optional { Jacket, Shirt, Pants, Hair, Skin, Shoes } overrides (pedestrian variety).
export function createCharacter(colors = null) {
  const root = cloneSkinned(src.scene);
  root.traverse((o) => {
    if (!o.isMesh) return;
    o.castShadow = true; o.receiveShadow = true; o.frustumCulled = false; // skinned bounds don't follow the pose
    const c = colors?.[o.material.name];
    if (c) { o.material = o.material.clone(); o.material.color.set(c); o.userData.ownMat = true; }
  });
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
  return { root, mixer, actions, play, stop, head: root.getObjectByName('Head') };
}

// Recolour a character's clothing in place (materials are cloned once per character).
export function applyOutfit(root, colors) {
  root.traverse((o) => {
    if (!o.isMesh || !colors[o.material.name]) return;
    if (!o.userData.ownMat) { o.material = o.material.clone(); o.userData.ownMat = true; }
    o.material.color.set(colors[o.material.name]);
  });
}
