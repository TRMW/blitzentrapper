import SetlistTracks from "./SetlistTracks";
import { displayTracks } from "./setlistLogic";

// The public, read-only setlist, when there's no setlist.fm one to show
// next to it.
export default function SetlistDisplay({ show, signedIn, onEdit }) {
  const { tracks } = displayTracks(show.setlistings, show.encore);

  if (tracks.length === 0 && !signedIn) return <div />;

  return (
    <div>
      <div className="setlist__header">
        <div className="setlist__header__title">Setlist</div>
        {signedIn && (
          <a className="setlist__header__action" onClick={onEdit}>
            {tracks.length ? "Edit" : "Add"}
          </a>
        )}
      </div>
      <SetlistTracks show={show} />
    </div>
  );
}
