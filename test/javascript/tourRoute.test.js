import { describe, expect, it } from "vitest";
import {
  animationDuration,
  buildTimeline,
  cumulativeLengths,
  curveLeg,
  groupColors,
  groupTours,
  partialRoute,
  timelineFrame,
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

describe("groupTours", () => {
  it("joins shows a couple of days apart and leaves the rest on their own", () => {
    const days = [ "2024-05-01", "2024-05-02", "2024-05-04", "2024-05-20", "2024-06-01", "2024-06-02" ];
    expect(groupTours(days, 2)).toEqual([ [ 0, 1, 2 ], [ 3 ], [ 4, 5 ] ]);
  });

  it("keeps same-day shows together", () => {
    expect(groupTours([ "2024-03-14", "2024-03-14" ], 2)).toEqual([ [ 0, 1 ] ]);
  });

  it("handles no shows", () => {
    expect(groupTours([], 2)).toEqual([]);
  });
});

describe("groupColors", () => {
  it("gives each tour the next colour and one-offs the shared colour", () => {
    const groups = [ [ 0, 1 ], [ 2 ], [ 3, 4 ], [ 5, 6 ] ];
    expect(groupColors(groups, [ "red", "blue" ], "grey")).toEqual([ "red", "grey", "blue", "red" ]);
  });
});

describe("curveLeg", () => {
  it("starts and ends at the stops and bows to the left of travel", () => {
    const points = curveLeg([ 0, 0 ], [ 10, 0 ]);
    expect(points[0]).toEqual([ 0, 0 ]);
    expect(points[points.length - 1]).toEqual([ 10, 0 ]);
    const middle = points[Math.floor(points.length / 2)];
    expect(middle[0]).toBeCloseTo(5);
    expect(middle[1]).toBeGreaterThan(0);
  });

  it("doesn't bend a leg between two shows in the same place", () => {
    expect(curveLeg([ 1, 1 ], [ 1, 1 ])).toEqual([ [ 1, 1 ], [ 1, 1 ] ]);
  });
});

describe("timelineFrame", () => {
  const coordinates = [ [ 0, 0 ], [ 10, 0 ], [ 20, 0 ], [ 30, 10 ] ];
  const timeline = buildTimeline(coordinates, [ [ 0, 1, 2 ], [ 3 ] ]);

  it("shows nothing before it starts", () => {
    expect(timelineFrame(timeline, -0.1)).toEqual({ lines: [], reached: -1 });
  });

  it("puts down a tour's first stop before drawing its line", () => {
    const { lines, reached } = timelineFrame(timeline, 0);
    expect(reached).toBe(0);
    expect(lines).toHaveLength(1);
    expect(lines[0].group).toBe(0);
  });

  it("only draws lines for tours, but reaches the one-off show at the end", () => {
    const { lines, reached } = timelineFrame(timeline, 1);
    expect(lines.map((l) => l.group)).toEqual([ 0 ]);
    expect(lines[0].line[lines[0].line.length - 1]).toEqual([ 20, 0 ]);
    expect(reached).toBe(3);
  });

  it("reaches stops in order as the tour draws", () => {
    const reachedAt = [ 0.1, 0.3, 0.5, 0.7, 0.9 ].map((p) => timelineFrame(timeline, p).reached);
    expect(reachedAt).toEqual([ ...reachedAt ].sort());
    expect(reachedAt).toContain(1);
  });
});
