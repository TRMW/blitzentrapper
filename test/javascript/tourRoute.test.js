import { describe, expect, it } from "vitest";
import {
  animationDuration,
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
