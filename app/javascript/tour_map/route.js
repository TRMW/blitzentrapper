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
