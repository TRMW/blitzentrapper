import { describe, expect, it } from "vitest";
import {
  animationDuration,
  cumulativeLengths,
  partialRoute,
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
