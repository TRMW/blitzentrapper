// Groups show rows by year, keeping the order the years first appear on the
// page, so badges arrive from the top of the page down.
export function rowsByYear(rows) {
  const years = new Map();
  rows.forEach((row) => {
    const year = row.dataset.setlistfmYear;
    if (!years.has(year)) years.set(year, []);
    years.get(year).push(row);
  });
  return years;
}

// Sorts elements into the order they appear in the document.
export function inDocumentOrder(elements) {
  return [ ...elements ].sort((a, b) =>
    (a.compareDocumentPosition(b) & Node.DOCUMENT_POSITION_FOLLOWING ? -1 : 1));
}
