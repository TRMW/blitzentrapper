import { Fragment } from "react";
import { displayTracks } from "./setlistLogic";

// Our own setlist's tracks, numbered, with the encore divider.
export default function SetlistTracks({ show }) {
  const { tracks, encoreAfter } = displayTracks(show.setlistings, show.encore);
  if (tracks.length === 0) return null;

  return (
    <div className="setlist__tracks">
      <ul>
        {tracks.map((setlisting, i) => (
          <Fragment key={setlisting.id}>
            {/* Numbered by index, not position, so blank slots collapse. */}
            <li className="setlist__track">
              <div className="setlist__track__position">{i + 1}.</div>
              <div className="setlist__track__display-title">{setlisting.song.title}</div>
            </li>
            {i + 1 === encoreAfter && (
              <div className="setlist__encore-display">Encore</div>
            )}
          </Fragment>
        ))}
      </ul>
    </div>
  );
}
