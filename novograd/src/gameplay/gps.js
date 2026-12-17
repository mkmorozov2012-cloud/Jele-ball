import { nearestNode, pathTo, nodePos } from '../world/roadGraph.js';

// Route along the street grid; points outside the city connect to the nearest edge intersection.
export function route(from, to) {
  const a = nearestNode(from.x, from.z);
  return [{ x: from.x, z: from.z }, nodePos(...a), ...pathTo(a, nearestNode(to.x, to.z)).map((n) => nodePos(...n)), { x: to.x, z: to.z }];
}
