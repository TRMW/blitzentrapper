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

// Splits stops (in date order) into runs where each show is at most
// `maxGapDays` after the one before. A run of two or more is a tour and gets
// a line; a run of one is a one-off show and is just a dot. `days` are ISO
// dates ("2024-05-02"). Returns arrays of stop indices.
export function groupTours(days, maxGapDays) {
  const groups = [];
  days.forEach((day, index) => {
    const previous = days[index - 1];
    const gap = previous === undefined ? Infinity : (Date.parse(day) - Date.parse(previous)) / DAY_MS;
    if (gap <= maxGapDays) {
      groups[groups.length - 1].push(index);
    } else {
      groups.push([ index ]);
    }
  });
  return groups;
}

// A gentle arc from `from` to `to`: a quadratic Bézier whose control point
// sits off the middle of the leg, always to the left of the direction of
// travel, so a tour reads as one flowing line. Includes both ends.
export function curveLeg(from, to, bend = 0.2, samples = 24) {
  const [ x1, y1 ] = from;
  const [ x2, y2 ] = to;
  const dx = x2 - x1;
  const dy = y2 - y1;
  if (dx === 0 && dy === 0) return [ from, to ];
  const cx = (x1 + x2) / 2 - dy * bend;
  const cy = (y1 + y2) / 2 + dx * bend;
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

// Lays the groups out for the animation. Each group gets its curved line,
// the line vertex each of its stops sits on, and a share of the animation:
// its line length plus a short beat for its first stop to appear, so one-off
// shows still take a moment to pop in.
export function buildTimeline(coordinates, groups) {
  const entries = groups.map((indices) => {
    const line = [ coordinates[indices[0]] ];
    const stopVertices = [ 0 ];
    for (let k = 1; k < indices.length; k++) {
      const leg = curveLeg(coordinates[indices[k - 1]], coordinates[indices[k]]);
      line.push(...leg.slice(1));
      stopVertices.push(line.length - 1);
    }
    const cumulative = cumulativeLengths(line);
    return { indices, line, cumulative, stopVertices, length: cumulative[cumulative.length - 1] };
  });

  const totalLength = entries.reduce((sum, entry) => sum + entry.length, 0);
  const beat = totalLength > 0 ? (totalLength / coordinates.length) * 0.5 : 1;
  const total = totalLength + beat * entries.length;
  let start = 0;
  entries.forEach((entry) => {
    entry.start = start / total;
    entry.beat = beat / total;
    entry.draw = entry.length / total;
    start += beat + entry.length;
  });
  return entries;
}

// The state of the animation at `progress` (0 to 1): the part of each tour's
// line drawn so far (keyed by group index; groups not yet started are left
// out) and the index of the last stop reached overall, or -1 before the first.
export function timelineFrame(timeline, progress) {
  const lines = [];
  let reached = -1;
  timeline.forEach((entry, group) => {
    if (progress < 1 && progress < entry.start) return;
    reached = entry.indices[0];
    if (entry.indices.length === 1) return;

    const drawn = progress >= 1 || entry.draw === 0
      ? 1
      : Math.min(1, Math.max(0, (progress - entry.start - entry.beat) / entry.draw));
    const { line, reached: vertex } = partialRoute(entry.line, entry.cumulative, drawn);
    lines.push({ group, line });
    const stopsReached = entry.stopVertices.filter((v) => v <= vertex).length;
    reached = entry.indices[stopsReached - 1];
  });
  return { lines, reached };
}

// A colour per group: tours take the palette's colours in turn, one-off shows
// all share `oneOffColor`.
export function groupColors(groups, palette, oneOffColor) {
  let tour = 0;
  return groups.map((indices) => (
    indices.length > 1 ? palette[tour++ % palette.length] : oneOffColor
  ));
}
