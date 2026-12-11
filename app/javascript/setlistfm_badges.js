// Adds "setlist!" badges to shows that have a setlist on setlist.fm but none
// of ours. setlist.fm's API terms don't let us store their setlists, so pages
// ask after they load, a year at a time (ShowsController#year_setlistfm), for
// every shows list: the archive, "Past shows in …" on show pages, and search
// results, which arrive later (application.js), so new lists are watched for.
// The tour map's hover cards hear about matches through a "setlistfm:badges"
// event.
import { inDocumentOrder, rowsByYear } from "./setlistfm_badges/years";

// A cached answer comes back at once and the badges just appear. A slower one
// would pop them in after the reader has started reading, so they fade in one
// after another, top to bottom.
const DELAY_THRESHOLD = 150;
const STAGGER = 60;

const requests = new Map();

function yearMatches(urlTemplate, year) {
  if (!requests.has(year)) {
    const started = performance.now();
    const request = fetch(urlTemplate.replace("YEAR", year), { headers: { Accept: "application/json" } })
      .then((response) => (response.ok ? response.json() : { shows: [] }))
      .then(({ shows }) => ({ shows, slow: performance.now() - started > DELAY_THRESHOLD }))
      .catch(() => ({ shows: [], slow: false }));
    requests.set(year, request);
  }
  return requests.get(year);
}

function addBadge(row) {
  const venue = row.querySelector(".shows-table__show__info__cell--venue strong");
  if (!venue) return null;
  const badge = document.createElement("span");
  badge.className = "callout";
  badge.title = "Setlist on setlist.fm";
  badge.textContent = "setlist!";
  venue.after(" ", badge);
  return badge;
}

function fadeIn(badges) {
  if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) return;
  inDocumentOrder(badges).forEach((badge, index) => {
    badge.classList.add("callout--fade-in");
    badge.style.animationDelay = `${index * STAGGER}ms`;
  });
}

async function badgeRows(urlTemplate, rows) {
  for (const [ year, yearRows ] of rowsByYear(rows)) {
    const { shows, slow } = await yearMatches(urlTemplate, year);
    const ids = new Set(shows.map(({ id }) => String(id)));
    const badges = yearRows
      .filter((row) => row.isConnected && ids.has(row.dataset.showId))
      .map(addBadge)
      .filter(Boolean);
    if (slow) fadeIn(badges);
    if (shows.length) {
      document.dispatchEvent(new CustomEvent("setlistfm:badges", { detail: { urls: shows.map(({ url }) => url) } }));
    }
  }
}

function scan(urlTemplate) {
  const rows = [ ...document.querySelectorAll("[data-setlistfm-year]:not([data-setlistfm-checked])") ];
  if (!rows.length) return;
  rows.forEach((row) => { row.dataset.setlistfmChecked = ""; });
  badgeRows(urlTemplate, rows);
}

document.addEventListener("DOMContentLoaded", () => {
  const config = document.querySelector("[data-setlistfm-year-url]");
  if (!config) return;
  const urlTemplate = config.dataset.setlistfmYearUrl;
  scan(urlTemplate);
  new MutationObserver(() => scan(urlTemplate)).observe(document.body, { childList: true, subtree: true });
});
