import { Fragment } from "react";

function encoreLabel(set, encoreCount) {
  if (set.name) return set.name;
  return encoreCount > 1 ? `Encore ${set.encore}` : "Encore";
}

function songNotes(song) {
  return [
    song.cover && `${song.cover} cover`,
    song.with && `with ${song.with}`,
    song.info,
    song.tape && "played from tape",
  ].filter(Boolean);
}

// Numbers for each set's songs, counting on across sets. Songs played
// from tape get none.
function trackNumbers(sets) {
  let played = 0;
  return sets.map((set) => set.songs.map((song) => (song.tape ? null : ++played)));
}

// A setlist from setlist.fm (see SetlistFm on the server). Their API terms
// require a followable link back wherever their data is shown.
export default function SetlistFmTracks({ setlist }) {
  const encoreCount = setlist.sets.filter((set) => set.encore).length;
  const numbers = trackNumbers(setlist.sets);

  return (
    <div className="setlist__tracks setlist__tracks--setlistfm">
      {setlist.sets.map((set, index) => (
        <Fragment key={index}>
          {set.encore ? (
            <div className="setlist__encore-display">{encoreLabel(set, encoreCount)}</div>
          ) : (set.name || index > 0) && (
            <div className="setlist__encore-display">{set.name || `Set ${index + 1}`}</div>
          )}
          <ul>
            {set.songs.map((song, i) => {
              const notes = songNotes(song);
              return (
                <li key={i} className={`setlist__track${song.tape ? " setlist__track--tape" : ""}`}>
                  <div className="setlist__track__position">{numbers[index][i] && `${numbers[index][i]}.`}</div>
                  <div className="setlist__track__display-title">
                    {song.name}
                    {notes.length > 0 && (
                      <span className="setlist__track__note"> ({notes.join("; ")})</span>
                    )}
                  </div>
                </li>
              );
            })}
          </ul>
        </Fragment>
      ))}
      <a className="setlist__source" href={setlist.url || "https://www.setlist.fm/"} target="_blank" rel="noreferrer">
        View this setlist on setlist.fm
      </a>
    </div>
  );
}
