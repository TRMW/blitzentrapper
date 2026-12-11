// Pure helpers for the tour map's animated route. Kept free of MapLibre so
// Vitest can cover them (test/javascript/tourRoute.test.js).

// Shifts each longitude by ±360° so no leg jumps more than 180°. A tour that
// goes from Tokyo to Los Angeles then crosses the Pacific instead of drawing
// a line the long way round through Europe.
export function unwrapLongitudes(coordinates) {
  const result = [];
  coordinates.forEach(([ lng, lat ], index) => {
    if (index === 0) {
      result.push([ lng, lat ]);
      return;
    }
    const previous = result[index - 1][0];
    let adjusted = lng;
    while (adjusted - previous > 180) adjusted -= 360;
    while (adjusted - previous < -180) adjusted += 360;
    result.push([ adjusted, lat ]);
  });
  return result;
}

// Running distance (in degrees, which is fine for pacing an animation) at
// each stop. cumulative[0] is 0 and the last entry is the route's length.
export function cumulativeLengths(coordinates) {
  const lengths = [ 0 ];
  for (let i = 1; i < coordinates.length; i++) {
    const [ x1, y1 ] = coordinates[i - 1];
    const [ x2, y2 ] = coordinates[i];
    lengths.push(lengths[i - 1] + Math.hypot(x2 - x1, y2 - y1));
  }
  return lengths;
}

// The route drawn up to `progress` (0 to 1) of its length. Returns the line's
// coordinates, ending at the moving head, and the index of the last stop the
// line has reached.
export function partialRoute(coordinates, cumulative, progress) {
  if (coordinates.length === 0) return { line: [], reached: -1 };

  const total = cumulative[cumulative.length - 1];
  if (progress >= 1 || total === 0) {
    return { line: coordinates.slice(), reached: coordinates.length - 1 };
  }

  const distance = Math.max(0, progress) * total;
  let reached = 0;
  while (reached + 1 < coordinates.length && cumulative[reached + 1] <= distance) {
    reached++;
  }

  const line = coordinates.slice(0, reached + 1);
  const next = coordinates[reached + 1];
  const segment = cumulative[reached + 1] - cumulative[reached];
  if (next && segment > 0) {
    const t = (distance - cumulative[reached]) / segment;
    const [ x1, y1 ] = coordinates[reached];
    line.push([ x1 + (next[0] - x1) * t, y1 + (next[1] - y1) * t ]);
  }
  return { line, reached };
}

// How long the line takes to draw: longer for busier years, within limits.
export function animationDuration(stopCount) {
  return Math.min(9000, Math.max(2500, stopCount * 150));
}

const DAY_MS = 24 * 60 * 60 * 1000;

function dayNumber(isoDate) {
  const [ y, m, d ] = isoDate.split("-").map(Number);
  return Date.UTC(y, m - 1, d) / DAY_MS;
}

// Splits date-ordered stops into runs where each show starts within
// `maxGapDays` of the previous one ending: a tour. Returns arrays of stop
// indexes; a run of one is a one-off show.
export function groupIntoTours(stops, maxGapDays = 2) {
  const groups = [];
  stops.forEach((stop, index) => {
    const current = groups[groups.length - 1];
    if (current) {
      const previous = stops[current[current.length - 1]];
      const gap = dayNumber(stop.start) - dayNumber(previous.end || previous.start);
      if (gap <= maxGapDays) {
        current.push(index);
        return;
      }
    }
    groups.push([ index ]);
  });
  return groups;
}

// A gentle arc between two points, bowing to the left of the direction of
// travel by `bend` of the distance between them.
function arc(a, b, samples, bend = 0.18) {
  const [ x1, y1 ] = a;
  const [ x2, y2 ] = b;
  const cx = (x1 + x2) / 2 - (y2 - y1) * bend;
  const cy = (y1 + y2) / 2 + (x2 - x1) * bend;
  const points = [];
  for (let i = 0; i <= samples; i++) {
    const t = i / samples;
    const u = 1 - t;
    points.push([
      u * u * x1 + 2 * u * t * cx + t * t * x2,
      u * u * y1 + 2 * u * t * cy + t * t * y2,
    ]);
  }
  return points;
}

// Centripetal Catmull-Rom point between p1 and p2 (alpha 0.5 avoids loops and
// overshoot on uneven spacing).
function catmullRom(p0, p1, p2, p3, t) {
  const knot = (a, b, ti) => ti + Math.max(Math.hypot(b[0] - a[0], b[1] - a[1]) ** 0.5, 1e-6);
  const t0 = 0;
  const t1 = knot(p0, p1, t0);
  const t2 = knot(p1, p2, t1);
  const t3 = knot(p2, p3, t2);
  const tt = t1 + (t2 - t1) * t;
  const lerp = (a, b, ta, tb) => {
    const w = tb === ta ? 0 : (tt - ta) / (tb - ta);
    return [ a[0] + (b[0] - a[0]) * w, a[1] + (b[1] - a[1]) * w ];
  };
  const a1 = lerp(p0, p1, t0, t1);
  const a2 = lerp(p1, p2, t1, t2);
  const a3 = lerp(p2, p3, t2, t3);
  const b1 = lerp(a1, a2, t0, t2);
  const b2 = lerp(a2, a3, t1, t3);
  return lerp(b1, b2, t1, t2);
}

// A smooth curve through a tour's stops. Returns the curve's points and, for
// each stop, the index of its point on the curve, so the animation knows when
// the line has reached it.
export function smoothPath(coordinates, samples = 16) {
  if (coordinates.length < 2) return { path: coordinates.slice(), stopPoints: coordinates.map((_, i) => i) };
  if (coordinates.length === 2) {
    return { path: arc(coordinates[0], coordinates[1], samples), stopPoints: [ 0, samples ] };
  }

  const path = [ coordinates[0] ];
  const stopPoints = [ 0 ];
  for (let i = 0; i < coordinates.length - 1; i++) {
    const p1 = coordinates[i];
    const p2 = coordinates[i + 1];
    // Mirror the end points so the curve leaves the first stop and reaches
    // the last one smoothly.
    const p0 = coordinates[i - 1] || [ 2 * p1[0] - p2[0], 2 * p1[1] - p2[1] ];
    const p3 = coordinates[i + 2] || [ 2 * p2[0] - p1[0], 2 * p2[1] - p1[1] ];
    const same = p1[0] === p2[0] && p1[1] === p2[1];
    for (let s = 1; s <= samples; s++) {
      path.push(same ? p2 : catmullRom(p0, p1, p2, p3, s / samples));
    }
    stopPoints.push(path.length - 1);
  }
  return { path, stopPoints };
}
