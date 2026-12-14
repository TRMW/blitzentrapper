// Choices shared by the page blocks' fields (config.jsx). The server renders
// the same choices (PagesHelper), so keep the values in step with it.
export const ALIGN = [
  { label: "Left", value: "left" },
  { label: "Center", value: "center" },
  { label: "Right", value: "right" }
];

export const VALIGN = [
  { label: "Top", value: "start" },
  { label: "Middle", value: "center" },
  { label: "Bottom", value: "end" }
];

export const SPACE = [
  { label: "None", value: "none" },
  { label: "Small", value: "small" },
  { label: "Medium", value: "medium" },
  { label: "Large", value: "large" }
];

export const WIDTHS = [
  { label: "Narrow", value: "narrow" },
  { label: "Normal", value: "normal" },
  { label: "Wide", value: "wide" },
  { label: "Full width", value: "full" }
];

export const SIZES = [
  { label: "Small", value: "small" },
  { label: "Medium", value: "medium" },
  { label: "Large", value: "large" },
  { label: "Huge", value: "huge" }
];

export const TEXT_SIZES = [
  { label: "Small", value: "small" },
  { label: "Normal", value: "normal" },
  { label: "Large", value: "large" }
];

export const WEIGHTS = [
  { label: "Light", value: "light" },
  { label: "Regular", value: "regular" },
  { label: "Bold", value: "bold" }
];

export const FONTS = [
  { label: "Heading font", value: "heading" },
  { label: "Body font", value: "body" }
];

export const YES_NO = [
  { label: "Yes", value: true },
  { label: "No", value: false }
];

export const MIN_HEIGHTS = [
  { label: "Fit the content", value: "none" },
  { label: "Short (240px)", value: "short" },
  { label: "Medium (400px)", value: "medium" },
  { label: "Tall (560px)", value: "tall" },
  { label: "Most of the screen", value: "screen" }
];

export const PANELS = [
  { label: "None", value: "none" },
  { label: "Dark (header color)", value: "dark" },
  { label: "Light (content panel color)", value: "light" }
];

export const COLUMN_LAYOUTS = [
  { label: "Two equal", value: "1-1" },
  { label: "Two, wider left", value: "2-1" },
  { label: "Two, wider right", value: "1-2" },
  { label: "Three equal", value: "1-1-1" },
  { label: "Four equal", value: "1-1-1-1" }
];

export const GRID_GAPS = [
  { label: "Thin lines", value: "lines" },
  { label: "Nothing", value: "none" },
  { label: "Small gap", value: "small" },
  { label: "Large gap", value: "large" }
];

export const BUTTON_STYLES = [
  { label: "Site button", value: "filled" },
  { label: "Outlined", value: "outlined" },
  { label: "Boxed italic (Wix headline)", value: "boxed" },
  { label: "Nav button", value: "nav" },
  { label: "Plain link", value: "link" }
];

export const IMAGE_FITS = [
  { label: "Natural size", value: "natural" },
  { label: "Fill the box (crop)", value: "cover" },
  { label: "Fit inside the box", value: "contain" }
];

export const PLAYER_SIZES = [
  { label: "Compact", value: "compact" },
  { label: "Large", value: "large" }
];

export const VIDEO_FRAMES = [
  { label: "Accent color ring", value: "accent" },
  { label: "None", value: "none" }
];

export const PAGE_LAYOUTS = [
  { label: "Full width (like /home)", value: "full" },
  { label: "Content panel (like the forum)", value: "panel" }
];

// Column counts for each COLUMN_LAYOUTS value.
export function columnCount(layout) {
  return String(layout || "1-1").split("-").length;
}

// YouTube video id from a watch, share, embed or shorts link (PagesHelper#page_youtube_id).
export function youtubeId(url) {
  const match = /(?:youtube\.com\/(?:watch\?(?:.*&)?v=|embed\/|shorts\/)|youtu\.be\/)([\w-]{11})/.exec(url || "");
  return match && match[1];
}

// Spotify's player URL for an open.spotify.com link (PagesHelper#page_spotify_src).
export function spotifySrc(url) {
  const match = /open\.spotify\.com\/(?:embed\/)?(track|album|playlist|artist|episode)\/(\w+)/.exec(url || "");
  return match && `https://open.spotify.com/embed/${match[1]}/${match[2]}`;
}

// http(s), on-site, mailto: and tel: links only (PagesHelper#page_url).
export function safeUrl(url) {
  return /^(https?:\/\/|\/|mailto:|tel:)/i.test(url || "") ? url : undefined;
}

export function hexColor(value) {
  return /^#[0-9a-f]{6}$/i.test(value || "") ? value : undefined;
}

// Images that ship with the site are stored as "builtin:<file>" (so their
// fingerprinted asset URLs can change); `builtins` maps file to URL
// (PagesHelper#page_image_url on the server).
export function imageSrc(src, builtins) {
  if (typeof src === "string" && src.startsWith("builtin:")) return builtins?.[src.slice(8)];
  return safeUrl(src);
}
