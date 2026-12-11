// Tour map at the top of the show archive pages (shows/archive.html.erb).
// Shows a few days apart or less are a tour: each tour is drawn as a curved
// line in its own colour, in date order. One-off shows are just dots. Map
// tiles come from OpenFreeMap, which is free and needs no API key.
import * as maplibregl from "maplibre-gl";
import "maplibre-gl/dist/maplibre-gl.css";
import {
  animationDuration,
  buildTimeline,
  groupColors,
  groupTours,
  timelineFrame,
  unwrapLongitudes,
} from "./tour_map/route";

const STYLE_URL = "https://tiles.openfreemap.org/styles/positron";
// Shows at most this many days apart are joined into one tour.
const TOUR_MAX_GAP_DAYS = 2;
const TOUR_COLORS = [
  "#d7191c", "#2c7bb6", "#1a9641", "#7b3294",
  "#f28e2b", "#0e9aa7", "#c51b7d", "#8c510a",
];
const ONE_OFF_COLOR = "#444";
// How long the hover card stays up after the pointer leaves a dot, so it can
// move onto the card and click the link.
const POPUP_HIDE_DELAY_MS = 250;

function linesCollection(lines, colors) {
  return {
    type: "FeatureCollection",
    features: lines.map(({ group, line }) => ({
      type: "Feature",
      properties: { color: colors[group] },
      geometry: { type: "LineString", coordinates: line },
    })),
  };
}

function stopsCollection(coordinates, stopColors) {
  return {
    type: "FeatureCollection",
    features: coordinates.map((coordinate, index) => ({
      type: "Feature",
      properties: { index, color: stopColors[index] },
      geometry: { type: "Point", coordinates: coordinate },
    })),
  };
}

function popupContent(stop) {
  const container = document.createElement("div");
  container.className = "tour-map__popup";
  const heading = document.createElement("div");
  const venue = document.createElement("a");
  venue.href = stop.url;
  venue.textContent = stop.venue;
  heading.append(venue);
  if (stop.setlist) {
    const badge = document.createElement("span");
    badge.className = "callout";
    badge.textContent = "setlist!";
    heading.append(" ", badge);
  }
  const date = document.createElement("div");
  date.textContent = stop.date;
  const place = document.createElement("div");
  place.textContent = stop.place;
  container.append(heading, date, place);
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

function addLayers(map, coordinates, stopColors) {
  map.addSource("tour-route", { type: "geojson", data: linesCollection([], []) });
  map.addSource("tour-stops", {
    type: "geojson",
    data: stopsCollection(coordinates, stopColors),
  });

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
      "circle-radius": 5,
      "circle-color": [ "get", "color" ],
      "circle-stroke-color": "#fff",
      "circle-stroke-width": 1.5,
    },
  });
}

function showStopsUpTo(map, reached) {
  map.setFilter("tour-stops", [ "<=", [ "get", "index" ], reached ]);
}

function animateRoute(map, timeline, colors, stopCount) {
  const source = map.getSource("tour-route");
  const reducedMotion = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  const duration = reducedMotion ? 0 : animationDuration(stopCount);
  let start = null;
  let lastReached = null;
  let frame = null;

  const draw = (timestamp) => {
    if (start === null) start = timestamp;
    const progress = duration === 0 ? 1 : (timestamp - start) / duration;
    const { lines, reached } = timelineFrame(timeline, progress);
    source.setData(linesCollection(lines, colors));
    if (reached !== lastReached) {
      showStopsUpTo(map, reached);
      lastReached = reached;
    }
    if (progress < 1) frame = requestAnimationFrame(draw);
  };

  frame = requestAnimationFrame(draw);
  return () => cancelAnimationFrame(frame);
}

// The show's card appears while the pointer is over its dot (or the card
// itself, so its link can be clicked). On touch screens, where there's no
// hover, the first tap on a dot shows the card and a second opens the show.
function addHoverCards(map, stops, coordinates) {
  const popup = new maplibregl.Popup({
    offset: 10,
    closeButton: false,
    closeOnClick: false,
    focusAfterOpen: false,
    maxWidth: "260px",
  });
  let shownIndex = null;
  let shownAt = 0;
  let hideTimer = null;

  const cancelHide = () => clearTimeout(hideTimer);
  const hide = () => {
    popup.remove();
    shownIndex = null;
  };
  const hideSoon = () => {
    cancelHide();
    hideTimer = setTimeout(hide, POPUP_HIDE_DELAY_MS);
  };
  const show = (index) => {
    cancelHide();
    if (shownIndex === index) return;
    shownIndex = index;
    shownAt = performance.now();
    popup.setLngLat(coordinates[index]).setDOMContent(popupContent(stops[index])).addTo(map);
    const element = popup.getElement();
    element.addEventListener("mouseenter", cancelHide);
    element.addEventListener("mouseleave", hideSoon);
  };

  map.on("mousemove", "tour-stops", (event) => {
    map.getCanvas().style.cursor = "pointer";
    show(event.features[0].properties.index);
  });
  map.on("mouseleave", "tour-stops", () => {
    map.getCanvas().style.cursor = "";
    hideSoon();
  });
  map.on("click", "tour-stops", (event) => {
    const index = event.features[0].properties.index;
    // A tap can arrive with a synthetic hover just before it; only a click
    // on a card that was already up opens the show.
    if (shownIndex === index && performance.now() - shownAt > 400) {
      window.location.assign(stops[index].url);
    } else {
      show(index);
    }
  });
  map.on("click", (event) => {
    const onStop = map.queryRenderedFeatures(event.point, { layers: [ "tour-stops" ] }).length > 0;
    if (!onStop) hide();
  });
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
  const groups = groupTours(stops.map((stop) => stop.day), TOUR_MAX_GAP_DAYS);
  const colors = groupColors(groups, TOUR_COLORS, ONE_OFF_COLOR);
  const stopColors = [];
  groups.forEach((indices, group) => indices.forEach((index) => { stopColors[index] = colors[group]; }));
  const timeline = buildTimeline(coordinates, groups);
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

  let cancel = () => {};
  const replay = () => {
    cancel();
    cancel = animateRoute(map, timeline, colors, stops.length);
  };

  map.addControl(new maplibregl.NavigationControl({ showCompass: false }), "top-right");
  map.addControl(new ReplayControl(replay), "top-right");

  map.on("load", () => {
    // Start the attribution collapsed to its (i) button so it doesn't cover
    // the route; MapLibre opens it on first load.
    element.querySelector(".maplibregl-ctrl-attrib")?.classList.remove("maplibregl-compact-show");
    addLayers(map, coordinates, stopColors);
    addHoverCards(map, stops, coordinates);
    replay();
  });

  return map;
}

document.addEventListener("DOMContentLoaded", () => {
  document.querySelectorAll(".tour-map").forEach(initTourMap);
});
