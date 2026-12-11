import { describe, expect, it } from "vitest";
import {
  animationDuration,
  buildTimeline,
  frameAt,
  popScale,
  cumulativeLengths,
  groupColor,
  groupIntoTours,
  partialRoute,
  smoothPath,
  unwrapLongitudes,
} from "../../app/javascript/tour_map/route";

describe("unwrapLongitudes", () => {
  it("leaves ordinary legs alone", () => {
    expect(unwrapLongitudes([ [ -122.7, 45.5 ], [ -73.9, 40.7 ] ])).toEqual([
      [ -122.7, 45.5 ],
      [ -73.9, 40.7 ],
    ]);
  });

  it("crosses the Pacific instead of going round the world", () => {
    const [ , la ] = unwrapLongitudes([ [ 139.7, 35.7 ], [ -118.2, 34.1 ] ]);
    expect(la[0]).toBeCloseTo(241.8);
  });
});

describe("partialRoute", () => {
  const coordinates = [ [ 0, 0 ], [ 10, 0 ], [ 10, 10 ] ];
  const cumulative = cumulativeLengths(coordinates);

  it("measures the route", () => {
    expect(cumulative).toEqual([ 0, 10, 20 ]);
  });

  it("starts at the first stop", () => {
    expect(partialRoute(coordinates, cumulative, 0)).toEqual({
      line: [ [ 0, 0 ], [ 0, 0 ] ],
      reached: 0,
    });
  });

  it("ends the line partway along a leg", () => {
    expect(partialRoute(coordinates, cumulative, 0.75)).toEqual({
      line: [ [ 0, 0 ], [ 10, 0 ], [ 10, 5 ] ],
      reached: 1,
    });
  });

  it("draws the whole route when done", () => {
    expect(partialRoute(coordinates, cumulative, 1)).toEqual({
      line: coordinates,
      reached: 2,
    });
  });

  it("handles a single stop and repeated stops", () => {
    expect(partialRoute([ [ 1, 2 ] ], [ 0 ], 0.5).reached).toBe(0);
    const same = [ [ 1, 2 ], [ 1, 2 ] ];
    expect(partialRoute(same, cumulativeLengths(same), 0.5).reached).toBe(1);
  });
});

describe("animationDuration", () => {
  it("stays within limits", () => {
    expect(animationDuration(1)).toBe(2500);
    expect(animationDuration(40)).toBe(6000);
    expect(animationDuration(500)).toBe(9000);
  });
});

describe("groupIntoTours", () => {
  it("joins shows up to two days apart and leaves the rest on their own", () => {
    const stops = [
      { start: "2024-03-01" },
      { start: "2024-03-02" },
      { start: "2024-03-04" },
      { start: "2024-03-10" },
      { start: "2024-05-01", end: "2024-05-03" },
      { start: "2024-05-05" },
      { start: "2024-08-10" },
    ];
    expect(groupIntoTours(stops)).toEqual([ [ 0, 1, 2 ], [ 3 ], [ 4, 5 ], [ 6 ] ]);
  });

  it("handles month and year boundaries", () => {
    expect(groupIntoTours([ { start: "2023-12-31" }, { start: "2024-01-02" } ])).toEqual([ [ 0, 1 ] ]);
  });
});

describe("smoothPath", () => {
  it("passes through every stop", () => {
    const stops = [ [ 0, 0 ], [ 10, 5 ], [ 20, 0 ], [ 30, 10 ] ];
    const { path, stopPoints } = smoothPath(stops, 8);
    stopPoints.forEach((point, i) => {
      expect(path[point][0]).toBeCloseTo(stops[i][0]);
      expect(path[point][1]).toBeCloseTo(stops[i][1]);
    });
    expect(path.length).toBe(1 + 3 * 8);
  });

  it("bows a two-stop tour into an arc", () => {
    const { path, stopPoints } = smoothPath([ [ 0, 0 ], [ 10, 0 ] ], 10);
    expect(stopPoints).toEqual([ 0, 10 ]);
    expect(path[5][1]).toBeGreaterThan(0);
    expect(path[10]).toEqual([ 10, 0 ]);
  });

  it("copes with two shows in the same place", () => {
    const { path } = smoothPath([ [ 0, 0 ], [ 0, 0 ], [ 5, 5 ] ], 4);
    path.forEach(([ x, y ]) => {
      expect(Number.isFinite(x) && Number.isFinite(y)).toBe(true);
    });
  });
});

describe("groupColor", () => {
  it("never repeats a color", () => {
    const colors = Array.from({ length: 200 }, (_, n) => groupColor(n));
    expect(new Set(colors).size).toBe(200);
    expect(colors[0]).toBe("hsl(0, 75%, 44%)");
  });
});

describe("buildTimeline and frameAt", () => {
  // A one-off show, a three-stop tour, then two more one-offs, in date order.
  const stops = [
    { start: "2024-01-01" },
    { start: "2024-02-01" }, { start: "2024-02-02" }, { start: "2024-02-03" },
    { start: "2024-03-01" },
    { start: "2024-04-01" },
  ];
  const coordinates = [ [ 0, 0 ], [ 10, 0 ], [ 20, 0 ], [ 20, 10 ], [ 30, 10 ], [ 40, 10 ] ];
  const timeline = buildTimeline(stops, coordinates);
  const at = (step) => frameAt(timeline, step / timeline.total);

  it("gives every show one equal step", () => {
    expect(timeline.items.map((item) => item.steps)).toEqual([ 1, 3, 1, 1 ]);
    expect(timeline.total).toBe(6);
  });

  it("shows the dots one at a time in date order, never two at once", () => {
    const shown = [];
    for (let i = 0; i <= 600; i++) {
      const { reached } = frameAt(timeline, i / 600);
      if (shown[shown.length - 1] !== reached) shown.push(reached);
    }
    expect(shown).toEqual([ -1, 0, 1, 2, 3, 4, 5 ]);
  });

  it("starts with an empty map", () => {
    expect(at(0)).toEqual({ lines: [], reached: -1 });
  });

  it("draws a tour leg before showing the stop it leads to", () => {
    // Halfway through the tour's first leg: its line has started, but the
    // second stop's dot isn't showing yet.
    const { lines, reached } = at(2.5);
    expect(reached).toBe(1);
    expect(lines).toHaveLength(1);
    const head = lines[0].geometry.coordinates.at(-1);
    expect(head[0]).toBeGreaterThan(10);
    expect(head[0]).toBeLessThan(20);
    expect(at(3).reached).toBe(2);
  });

  it("keeps later one-off shows hidden until their turn", () => {
    expect(at(4.9).reached).toBe(3);
    expect(at(5).reached).toBe(4);
    expect(at(5.9).reached).toBe(4);
    expect(at(6).reached).toBe(5);
  });

  it("shows everything at the end", () => {
    const { lines, reached } = at(6);
    expect(reached).toBe(5);
    expect(lines[0].geometry.coordinates.at(-1)).toEqual([ 20, 10 ]);
  });
});

describe("popScale", () => {
  it("grows from nothing to full size", () => {
    expect(popScale(0)).toBe(0);
    expect(popScale(1)).toBe(1);
  });

  it("overshoots full size a little before settling", () => {
    const peak = Math.max(...Array.from({ length: 99 }, (_, i) => popScale((i + 1) / 100)));
    expect(peak).toBeGreaterThan(1.05);
    expect(peak).toBeLessThan(1.15);
  });
});
