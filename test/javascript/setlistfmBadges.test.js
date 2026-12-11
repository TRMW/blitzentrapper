import { describe, expect, it } from "vitest";
import { inDocumentOrder, rowsByYear } from "../../app/javascript/setlistfm_badges/years";

function row(year, id) {
  const element = document.createElement("div");
  element.dataset.setlistfmYear = year;
  element.dataset.showId = id;
  return element;
}

describe("rowsByYear", () => {
  it("keeps years in the order they first appear", () => {
    const rows = [ row("2012", "1"), row("2010", "2"), row("2012", "3") ];
    const years = rowsByYear(rows);
    expect([ ...years.keys() ]).toEqual([ "2012", "2010" ]);
    expect(years.get("2012").map((r) => r.dataset.showId)).toEqual([ "1", "3" ]);
  });
});

describe("inDocumentOrder", () => {
  it("sorts elements top to bottom", () => {
    const parent = document.createElement("div");
    const [ a, b, c ] = [ 1, 2, 3 ].map(() => parent.appendChild(document.createElement("span")));
    expect(inDocumentOrder([ c, a, b ])).toEqual([ a, b, c ]);
  });
});
