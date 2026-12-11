// Tour map at the top of the show archive pages (shows/archive.html.erb).
// Draws a red line through the period's shows in date order. Map tiles come
// from OpenFreeMap, which is free and needs no API key.
import * as maplibregl from "maplibre-gl";
import "maplibre-gl/dist/maplibre-gl.css";
import {
  animationDuration,
  cumulativeLengths,
  partialRoute,
  unwrapLongitudes,
} from "./tour_map/route";

const STYLE_URL = "https://tiles.openfreemap.org/styles/positron";
const ROUTE_COLOR = "#d7191c";

function lineFeature(coordinates) {
  return {
    type: "Feature",
    properties: {},
    geometry: { type: "LineString", coordinates },
  };
}

function stopsCollection(stops, coordinates) {
  return {
    type: "FeatureCollection",
    features: stops.map((stop, index) => ({
      type: "Feature",
      properties: { index },
      geometry: { type: "Point", coordinates: coordinates[index] },
    })),
  };
}

function popupContent(stop) {
  const container = document.createElement("div");
  container.className = "tour-map__popup";
  const venue = document.createElement("a");
  venue.href = stop.url;
  venue.textContent = stop.venue;
  const details = document.createElement("div");
  details.textContent = `${stop.date} · ${stop.place}`;
  container.append(venue, details);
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

function addLayers(map, stops, coordinates) {
  map.addSource("tour-route", { type: "geojson", data: lineFeature([]) });
  map.addSource("tour-stops", {
    type: "geojson",
    data: stopsCollection(stops, coordinates),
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
    paint: { "line-color": ROUTE_COLOR, "line-width": 3 },
  });
  map.addLayer({
    id: "tour-stops",
    type: "circle",
    source: "tour-stops",
    filter: [ "<=", [ "get", "index" ], -1 ],
    paint: {
      "circle-radius": 4,
      "circle-color": ROUTE_COLOR,
      "circle-stroke-color": "#fff",
      "circle-stroke-width": 1.5,
    },
  });
}

function showStopsUpTo(map, reached) {
  map.setFilter("tour-stops", [ "<=", [ "get", "index" ], reached ]);
}

function animateRoute(map, coordinates) {
  const cumulative = cumulativeLengths(coordinates);
  const source = map.getSource("tour-route");
  const reducedMotion = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  const duration = reducedMotion ? 0 : animationDuration(coordinates.length);
  let start = null;
  let lastReached = null;
  let frame = null;

  const draw = (timestamp) => {
    if (start === null) start = timestamp;
    const progress = duration === 0 ? 1 : (timestamp - start) / duration;
    const { line, reached } = partialRoute(coordinates, cumulative, progress);
    source.setData(lineFeature(line));
    if (reached !== lastReached) {
      showStopsUpTo(map, reached);
      lastReached = reached;
    }
    if (progress < 1) frame = requestAnimationFrame(draw);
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

  let cancel = () => {};
  const replay = () => {
    cancel();
    cancel = animateRoute(map, coordinates);
  };

  map.addControl(new maplibregl.NavigationControl({ showCompass: false }), "top-right");
  map.addControl(new ReplayControl(replay), "top-right");

  map.on("load", () => {
    // Start the attribution collapsed to its (i) button so it doesn't cover
    // the route; MapLibre opens it on first load.
    element.querySelector(".maplibregl-ctrl-attrib")?.classList.remove("maplibregl-compact-show");
    addLayers(map, stops, coordinates);
    replay();
  });

  map.on("click", "tour-stops", (event) => {
    const index = event.features[0].properties.index;
    new maplibregl.Popup({ offset: 8, closeButton: false })
      .setLngLat(coordinates[index])
      .setDOMContent(popupContent(stops[index]))
      .addTo(map);
  });
  map.on("mouseenter", "tour-stops", () => { map.getCanvas().style.cursor = "pointer"; });
  map.on("mouseleave", "tour-stops", () => { map.getCanvas().style.cursor = ""; });

  return map;
}

document.addEventListener("DOMContentLoaded", () => {
  document.querySelectorAll(".tour-map").forEach(initTourMap);
});
