import { lineAt } from '../config.js';

// Points relative to a block: side 'w'|'e'|'s'|'n' of block (bx,bz), t in 0..1 along that side.
// walk(): on the sidewalk, 2.5 m from the kerb. lane(): kerbside lane of the adjacent road,
// with the heading of right-hand traffic there.
const edge = (b) => [lineAt(b) + 8, lineAt(b + 1) - 8];
export function walk(bx, bz, side, t) {
  const [x0, x1] = edge(bx), [z0, z1] = edge(bz);
  if (side === 'w') return { x: x0 + 2.5, z: z0 + (z1 - z0) * t };
  if (side === 'e') return { x: x1 - 2.5, z: z0 + (z1 - z0) * t };
  if (side === 's') return { x: x0 + (x1 - x0) * t, z: z0 + 2.5 };
  return { x: x0 + (x1 - x0) * t, z: z1 - 2.5 };
}
export function lane(bx, bz, side, t) {
  const [x0, x1] = edge(bx), [z0, z1] = edge(bz);
  if (side === 'w') return { x: lineAt(bx) + 5.6, z: z0 + (z1 - z0) * t, h: Math.PI };
  if (side === 'e') return { x: lineAt(bx + 1) - 5.6, z: z0 + (z1 - z0) * t, h: 0 };
  if (side === 's') return { x: x0 + (x1 - x0) * t, z: lineAt(bz) + 5.6, h: Math.PI / 2 };
  return { x: x0 + (x1 - x0) * t, z: lineAt(bz + 1) - 5.6, h: -Math.PI / 2 };
}

export const DEALER = { name: 'Автосалон «Магистраль»', pos: walk(7, 1, 'w', 0.45), car: lane(7, 1, 'w', 0.62) };
export const TAILOR = { name: 'Ателье «Шов»', pos: walk(3, 5, 'e', 0.5) };

// Properties: safehouse (save, sleep, respawn) with a garage that keeps one car per slot.
export const PROPERTIES = [
  { id: 'flat', name: 'Квартира на Литейной', price: 3000, pos: walk(2, 6, 'n', 0.4), garage: lane(2, 6, 'n', 0.62), slots: 1 },
  { id: 'loft', name: 'Лофт в Промзоне', price: 9000, pos: walk(1, 8, 'e', 0.35), garage: lane(1, 8, 'e', 0.6), slots: 2, income: 150 },
  { id: 'villa', name: 'Вилла на Серебряных холмах', price: 30000, pos: walk(8, 1, 'w', 0.4), garage: lane(8, 1, 'w', 0.6), slots: 3, income: 400 },
];
