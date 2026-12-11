// Tour map at the top of the show archive pages (shows/archive.html.erb).
// Draws each tour (shows a couple of days apart or less) as a curved line in
// its own color, in date order, and one-off shows as dots. Map tiles come
// from OpenFreeMap, which is free and needs no API key.
import * as maplibregl from "maplibre-gl";
import "maplibre-gl/dist/maplibre-gl.css";
import {
  animationDuration,
  buildTimeline,
  frameAt,
  popScale,
  unwrapLongitudes,
} from "./tour_map/route";

const STYLE_URL = "https://tiles.openfreemap.org/styles/positron";

function featureCollection(features) {
  return { type: "FeatureCollection", features };
}

function stopsCollection(stops, coordinates, timeline) {
  const colors = [];
  timeline.items.forEach((item) => item.indexes.forEach((i) => { colors[i] = item.color; }));
  return featureCollection(stops.map((stop, index) => ({
    type: "Feature",
    properties: { index, color: colors[index] },
    geometry: { type: "Point", coordinates: coordinates[index] },
  })));
}

function popupContent(stop, { link }) {
  const container = document.createElement("div");
  container.className = "tour-map__popup";
  const venue = document.createElement(link ? "a" : "strong");
  venue.className = "tour-map__popup__venue";
  if (link) venue.href = stop.url;
  venue.textContent = stop.venue;
  const lines = [ venue ];
  const badges = [];
  if (stop.setlist) badges.push("setlist!");
  if (stop.comments > 0) badges.push(`${stop.comments} ${stop.comments === 1 ? "comment" : "comments"}!`);
  badges.forEach((text) => {
    const badge = document.createElement("span");
    badge.className = "callout";
    badge.textContent = text;
    lines.push(" ", badge);
  });
  const city = document.createElement("div");
  city.textContent = stop.place;
  const date = document.createElement("div");
  date.className = "tour-map__popup__date";
  date.textContent = stop.date;
  container.append(...lines, city, date);
  return container;
}

function fitToStops(map, coordinates) {
  if (coordinates.length === 1) {
    map.jumpTo({ center: coordinates[0], zoom: 5 });
    return;
  }
  const bounds = coordinates.reduce(
    (b, c) => b.extend(c),
    new maplibregl.LngLatBounds(coordinates[0], coordinates[0])
  );
  // Extra room on the right keeps stops clear of the zoom and replay buttons.
  map.fitBounds(bounds, {
    padding: { top: 40, bottom: 40, left: 40, right: 70 },
    maxZoom: 7,
    animate: false,
  });
}

function addLayers(map, stopFeatures) {
  map.addSource("tour-route", { type: "geojson", data: featureCollection([]) });
  map.addSource("tour-stops", { type: "geojson", data: stopFeatures, promoteId: "index" });

  map.addLayer({
    id: "tour-route-casing",
    type: "line",
    source: "tour-route",
    layout: { "line-join": "round", "line-cap": "round" },
    paint: { "line-color": "#fff", "line-width": 6, "line-opacity": 0.8 },
  });
  map.addLayer({
    id: "tour-route",
    type: "line",
    source: "tour-route",
    layout: { "line-join": "round", "line-cap": "round" },
    paint: { "line-color": [ "get", "color" ], "line-width": 3 },
  });
  map.addLayer({
    id: "tour-stops",
    type: "circle",
    source: "tour-stops",
    filter: [ "<=", [ "get", "index" ], -1 ],
    paint: {
      // "scale" grows each dot in as it appears (see animateRoute).
      "circle-radius": [
        "*",
        [ "case", [ "boolean", [ "feature-state", "hover" ], false ], 7, 5 ],
        [ "coalesce", [ "feature-state", "scale" ], 1 ],
      ],
      "circle-color": [ "get", "color" ],
      "circle-stroke-color": "#fff",
      "circle-stroke-width": [ "*", 1.5, [ "min", 1, [ "coalesce", [ "feature-state", "scale" ], 1 ] ] ],
    },
  });
}

// How long a dot takes to pop in once the line reaches it.
const POP_DURATION = 450;

function animateRoute(map, timeline, stopCount) {
  const source = map.getSource("tour-route");
  const reducedMotion = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  const duration = reducedMotion ? 0 : animationDuration(stopCount);
  const setScale = (index, scale) => map.setFeatureState({ source: "tour-stops", id: index }, { scale });
  // Dots still popping in, by stop index, with the time each appeared.
  const popping = new Map();
  let start = null;
  let lastReached = -1;
  let frame = null;

  map.setFilter("tour-stops", [ "<=", [ "get", "index" ], -1 ]);
  for (let index = 0; index < stopCount; index++) setScale(index, reducedMotion ? 1 : 0);

  const draw = (timestamp) => {
    if (start === null) start = timestamp;
    const progress = duration === 0 ? 1 : (timestamp - start) / duration;
    const { lines, reached } = frameAt(timeline, progress);
    source.setData(featureCollection(lines));
    if (reached !== lastReached) {
      map.setFilter("tour-stops", [ "<=", [ "get", "index" ], reached ]);
      if (!reducedMotion) for (let index = lastReached + 1; index <= reached; index++) popping.set(index, timestamp);
      lastReached = reached;
    }
    popping.forEach((appeared, index) => {
      const t = (timestamp - appeared) / POP_DURATION;
      setScale(index, popScale(t));
      if (t >= 1) popping.delete(index);
    });
    if (progress < 1 || popping.size > 0) frame = requestAnimationFrame(draw);
  };

  frame = requestAnimationFrame(draw);
  return () => cancelAnimationFrame(frame);
}

class ReplayControl {
  constructor(onReplay) {
    this.onReplay = onReplay;
  }

  onAdd() {
    this.container = document.createElement("div");
    this.container.className = "maplibregl-ctrl maplibregl-ctrl-group";
    const button = document.createElement("button");
    button.type = "button";
    button.className = "tour-map__replay";
    button.title = "Replay the tour";
    button.setAttribute("aria-label", "Replay the tour");
    button.textContent = "↻";
    button.addEventListener("click", this.onReplay);
    this.container.append(button);
    return this.container;
  }

  onRemove() {
    this.container.remove();
  }
}

export function initTourMap(element) {
  const stops = JSON.parse(element.dataset.stops || "[]");
  if (stops.length === 0) return null;

  // MapLibre normally finds its web worker next to its own module, which
  // doesn't work once esbuild has bundled it. `yarn build` writes the worker
  // to app/assets/builds and the view passes its fingerprinted path.
  if (element.dataset.workerUrl) maplibregl.setWorkerUrl(element.dataset.workerUrl);

  const coordinates = unwrapLongitudes(stops.map((stop) => [ stop.lng, stop.lat ]));
  const map = new maplibregl.Map({
    container: element,
    style: STYLE_URL,
    attributionControl: { compact: true },
    cooperativeGestures: true,
    dragRotate: false,
    pitchWithRotate: false,
    touchPitch: false,
  });
  map.touchZoomRotate.disableRotation();
  fitToStops(map, coordinates);

  const timeline = buildTimeline(stops, coordinates);
  let cancel = () => {};
  const replay = () => {
    cancel();
    cancel = animateRoute(map, timeline, stops.length);
  };

  map.addControl(new maplibregl.NavigationControl({ showCompass: false }), "top-right");
  map.addControl(new ReplayControl(replay), "top-right");

  map.on("load", () => {
    // Start the attribution collapsed to its (i) button so it doesn't cover
    // the route; MapLibre opens it on first load.
    element.querySelector(".maplibregl-ctrl-attrib")?.classList.remove("maplibregl-compact-show");
    addLayers(map, stopsCollection(stops, coordinates, timeline));
    replay();
  });

  // Hovering a dot shows the show's details and clicking it opens the show.
  // Touch screens can't hover, so there a tap shows the details, with a link.
  const canHover = window.matchMedia("(hover: hover)").matches;
  const popup = new maplibregl.Popup({ offset: 10, closeButton: !canHover, closeOnClick: !canHover, maxWidth: "240px" });
  let hovered = null;
  const setHovered = (index) => {
    if (hovered !== null) map.setFeatureState({ source: "tour-stops", id: hovered }, { hover: false });
    hovered = index;
    if (hovered !== null) map.setFeatureState({ source: "tour-stops", id: hovered }, { hover: true });
  };
  const showPopup = (index) => {
    popup.setLngLat(coordinates[index])
      .setDOMContent(popupContent(stops[index], { link: !canHover }))
      .addTo(map);
  };

  map.on("mousemove", "tour-stops", (event) => {
    const index = event.features[0].properties.index;
    map.getCanvas().style.cursor = "pointer";
    if (!canHover || index === hovered) return;
    setHovered(index);
    showPopup(index);
  });
  map.on("mouseleave", "tour-stops", () => {
    map.getCanvas().style.cursor = "";
    if (!canHover) return;
    setHovered(null);
    popup.remove();
  });
  map.on("click", "tour-stops", (event) => {
    const index = event.features[0].properties.index;
    if (canHover) {
      window.location.href = stops[index].url;
    } else {
      showPopup(index);
    }
  });

  if (element.dataset.setlistfmUrl) addSetlistFmBadges(element.dataset.setlistfmUrl, stops);
  return map;
}

// setlist.fm's setlists can't be stored with our shows (their API terms), so
// archive pages ask which shows have one after the page loads, then badge
// them in the list below the map and in the map's hover cards.
// A cached answer comes back at once and the badges just appear. A slower
// one would pop them in after the reader has started reading, so they fade in
// one after another, top to bottom.
const BADGE_DELAY_THRESHOLD = 150;
const BADGE_STAGGER = 60;

function addSetlistFmBadges(url, stops) {
  const started = performance.now();
  fetch(url, { headers: { Accept: "application/json" } })
    .then((response) => (response.ok ? response.json() : { shows: [] }))
    .then(({ shows }) => {
      const badges = [];
      shows.forEach(({ id, url: showUrl }) => {
        stops.forEach((stop) => {
          if (stop.url === showUrl) stop.setlist = true;
        });
        const venue = document.querySelector(
          `.shows-table__show[data-show-id="${id}"] .shows-table__show__info__cell--venue strong`
        );
        if (!venue) return;
        const badge = document.createElement("span");
        badge.className = "callout";
        badge.title = "Setlist on setlist.fm";
        badge.textContent = "setlist!";
        venue.after(" ", badge);
        badges.push(badge);
      });
      const delayed = performance.now() - started > BADGE_DELAY_THRESHOLD;
      const reduced = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
      if (delayed && !reduced) fadeInInOrder(badges);
    })
    .catch(() => {});
}

function fadeInInOrder(badges) {
  badges
    .sort((a, b) => (a.compareDocumentPosition(b) & Node.DOCUMENT_POSITION_FOLLOWING ? -1 : 1))
    .forEach((badge, index) => {
      badge.classList.add("callout--fade-in");
      badge.style.animationDelay = `${index * BADGE_STAGGER}ms`;
    });
}

document.addEventListener("DOMContentLoaded", () => {
  document.querySelectorAll(".tour-map").forEach(initTourMap);
});
