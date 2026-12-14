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

// Distance in kilometres between two stops ({ lat, lng }), along the
// Earth's surface.
export function distanceKm(a, b) {
  const rad = Math.PI / 180;
  const dLat = (b.lat - a.lat) * rad;
  const dLng = (b.lng - a.lng) * rad;
  const h = Math.sin(dLat / 2) ** 2 +
    Math.cos(a.lat * rad) * Math.cos(b.lat * rad) * Math.sin(dLng / 2) ** 2;
  return 2 * 6371 * Math.asin(Math.min(1, Math.sqrt(h)));
}

// Splits date-ordered stops into tours. A show joins the tour before it when
// it starts within `maxGapDays` of the previous show ending, or after a
// longer break of up to `maxBreakDays` (days off mid-tour, a travel day
// between countries) as long as it's within `maxBreakKm` of that show. A
// long break and a long jump, such as flying home from Europe, starts a new
// tour. Returns arrays of stop indexes; a run of one is a one-off show.
export function groupIntoTours(stops, { maxGapDays = 2, maxBreakDays = 4, maxBreakKm = 1500 } = {}) {
  const groups = [];
  stops.forEach((stop, index) => {
    const current = groups[groups.length - 1];
    if (current) {
      const previous = stops[current[current.length - 1]];
      const gap = dayNumber(stop.start) - dayNumber(previous.end || previous.start);
      const nearby = previous.lat == null || stop.lat == null || distanceKm(previous, stop) <= maxBreakKm;
      if (gap <= maxGapDays || (gap <= maxBreakDays && nearby)) {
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
function arc(a, b, samples, bend = 0.25) {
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

function rotate([ x, y ], radians) {
  const c = Math.cos(radians);
  const sn = Math.sin(radians);
  return [ x * c - y * sn, x * sn + y * c ];
}

function scaleTo(vector, length) {
  const current = Math.hypot(vector[0], vector[1]);
  return current === 0 ? [ 0, 0 ] : [ vector[0] / current * length, vector[1] / current * length ];
}

// Unit directions for a flowing curve through the stops: at each stop the
// line runs parallel to the chord from the stop before to the stop after. At
// the ends it leans off the first and last legs so those bow too.
function directions(points, endLean = 0.5) {
  const last = points.length - 1;
  return points.map((p, i) => {
    let d;
    if (i === 0) d = rotate([ points[1][0] - p[0], points[1][1] - p[1] ], endLean);
    else if (i === last) d = rotate([ p[0] - points[i - 1][0], p[1] - points[i - 1][1] ], -endLean);
    else d = [ points[i + 1][0] - points[i - 1][0], points[i + 1][1] - points[i - 1][1] ];
    return scaleTo(d, 1);
  });
}

function bezier(p0, c1, c2, p1, t) {
  const u = 1 - t;
  const a = u * u * u;
  const b = 3 * u * u * t;
  const c = 3 * u * t * t;
  const d = t * t * t;
  return [ a * p0[0] + b * c1[0] + c * c2[0] + d * p1[0], a * p0[1] + b * c1[1] + c * c2[1] + d * p1[1] ];
}

// A smooth, flowing curve through a tour's stops. Returns the curve's points
// and, for each stop, the index of its point on the curve, so the animation
// knows when the line has reached it.
export function smoothPath(coordinates, samples = 16) {
  if (coordinates.length < 2) return { path: coordinates.slice(), stopPoints: coordinates.map((_, i) => i) };
  if (coordinates.length === 2) {
    return { path: arc(coordinates[0], coordinates[1], samples), stopPoints: [ 0, samples ] };
  }

  // Each leg is a cubic Bézier whose handles follow those directions and are
  // a fixed share (`flow`) of that leg's own length, so long legs swing wide
  // and short hops stay tight instead of looping.
  const flow = 0.4;
  const dirs = directions(coordinates);
  const path = [ coordinates[0] ];
  const stopPoints = [ 0 ];
  for (let i = 0; i < coordinates.length - 1; i++) {
    const p0 = coordinates[i];
    const p1 = coordinates[i + 1];
    const handle = Math.hypot(p1[0] - p0[0], p1[1] - p0[1]) * flow;
    const c1 = [ p0[0] + dirs[i][0] * handle, p0[1] + dirs[i][1] * handle ];
    const c2 = [ p1[0] - dirs[i + 1][0] * handle, p1[1] - dirs[i + 1][1] * handle ];
    for (let step = 1; step <= samples; step++) path.push(bezier(p0, c1, c2, p1, step / samples));
    stopPoints.push(path.length - 1);
  }
  return { path, stopPoints };
}

// A distinct color for the nth tour or one-off show. Hues step round the
// color wheel by the golden angle, so no two groups share a color however
// many there are, and neighbours in time always contrast. The first is red.
export function groupColor(n) {
  const hue = Math.round((n * 137.508) % 360);
  return `hsl(${hue}, 75%, 44%)`;
}

// Lays the tours and one-off shows out on one timeline in date order, one
// step per show: each step ends with that show's dot appearing. Within a tour
// the step draws the line to the stop before its dot appears; for a one-off
// show, or a tour's first stop, it's a short pause.
export function buildTimeline(stops, coordinates) {
  let offset = 0;
  const items = groupIntoTours(stops).map((indexes, number) => {
    // Every tour and every one-off show gets a color of its own.
    const item = { indexes, color: groupColor(number), offset, steps: indexes.length };
    if (indexes.length > 1) {
      const { path, stopPoints } = smoothPath(indexes.map((i) => coordinates[i]));
      Object.assign(item, { path, stopPoints, cumulative: cumulativeLengths(path) });
    }
    offset += item.steps;
    return item;
  });
  return { items, total: offset };
}

// The tour lines drawn at `progress` (0 to 1) and the latest stop whose dot
// is showing (-1 for none). Stops are numbered in date order, so every stop
// up to `reached` is showing.
export function frameAt(timeline, progress) {
  const position = Math.min(1, Math.max(0, progress)) * timeline.total;
  const lines = [];
  let reached = -1;
  for (const item of timeline.items) {
    // Steps since this item's first dot appeared.
    const local = position - item.offset - 1;
    if (local < 0) break;
    reached = item.indexes[0];
    if (!item.path) continue;

    const legs = item.steps - 1;
    const done = Math.min(local, legs);
    const leg = Math.floor(done);
    reached = item.indexes[leg];
    const { path, stopPoints, cumulative } = item;
    const total = cumulative[cumulative.length - 1];
    let distance = total;
    if (leg < legs) {
      const from = cumulative[stopPoints[leg]];
      distance = from + (done - leg) * (cumulative[stopPoints[leg + 1]] - from);
    }
    const { line } = partialRoute(path, cumulative, total > 0 ? distance / total : 1);
    lines.push({
      type: "Feature",
      properties: { color: item.color },
      geometry: { type: "LineString", coordinates: line },
    });
  }
  return { lines, reached };
}

// A dot's size while it pops in, `t` from 0 to 1 of the pop: it grows from
// nothing, overshoots its full size a little, and settles back.
export function popScale(t) {
  if (t >= 1) return 1;
  if (t <= 0) return 0;
  const overshoot = 1.70158;
  const u = t - 1;
  return 1 + (overshoot + 1) * u * u * u + overshoot * u * u;
}
