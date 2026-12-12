import { useCallback, useEffect, useState } from "react";
import SetlistEditor from "./SetlistEditor";
import SetlistDisplay from "./SetlistDisplay";
import SetlistTabs from "./SetlistTabs";
import SetlistTracks from "./SetlistTracks";
import SetlistFmTracks from "./SetlistFmTracks";
import SetlistRecording from "./SetlistRecording";
import { displayTracks } from "./setlistLogic";

async function saveSetlist(showId, setlistings, encore) {
  const csrfToken = document.querySelector("meta[name=csrf-token]")?.content;
  const response = await fetch(`/shows/${showId}`, {
    method: "PUT",
    headers: {
      "Content-Type": "application/json",
      "Accept": "application/json",
      "X-CSRF-Token": csrfToken,
      "X-Requested-With": "XMLHttpRequest",
    },
    body: JSON.stringify({ show: { setlistings, encore } }),
  });
  const data = response.ok ? await response.json() : null;
  // The controller answers validation failures with HTTP 200 and
  // { status: 422, errors: [...] }.
  if (!data || data.status === 422) {
    throw new Error(data?.errors?.join(", ") || `HTTP ${response.status}`);
  }
}

// The show's setlist from setlist.fm: null until it has loaded, and when
// there isn't one. It's loaded after the page so the page never waits on
// setlist.fm, and nothing shows for it until it's there.
function useSetlistFm(url) {
  const [ setlist, setSetlist ] = useState(null);

  useEffect(() => {
    if (!url) return;
    let current = true;
    fetch(url, { headers: { "Accept": "application/json", "X-Requested-With": "XMLHttpRequest" } })
      .then((response) => (response.status === 200 ? response.json() : null))
      .catch(() => null)
      .then((data) => {
        if (current) setSetlist(data?.sets?.length ? data : null);
      });
    return () => { current = false; };
  }, [ url ]);

  return setlist;
}

// "Setlist (via setlist.fm)", with setlist.fm linking to the setlist there,
// as setlist.fm's API terms ask.
function setlistFmLabel(setlist) {
  return (
    <>
      {"Setlist (via "}
      <a
        className="setlist__tab__action"
        href={setlist.url || "https://www.setlist.fm/"}
        target="_blank"
        rel="noreferrer"
        onClick={(event) => event.stopPropagation()}
      >
        setlist.fm
      </a>
      {")"}
    </>
  );
}

// Shows the setlist, and lets signed-in users switch to the editor. When
// the show has a recording on the Internet Archive, or setlist.fm also has a
// setlist for it (once it has loaded), the header becomes tabs: the
// Recording first, then ours ("Setlist (edit)"), then setlist.fm's. Without
// a setlist of our own, signed-in users get an "Add Setlist" tab that opens
// the editor.
export default function Setlist({ initialShow, allSongs, signedIn, setlistfmUrl, recordings = [] }) {
  const [ show, setShow ] = useState(initialShow);
  const [ editing, setEditing ] = useState(false);
  const [ activeTab, setActiveTab ] = useState(null);
  const [ playing, setPlaying ] = useState(false);
  const onPlayingChange = useCallback((value) => setPlaying(value), []);
  const setlistfm = useSetlistFm(setlistfmUrl);

  const hasRecording = recordings.length > 0;
  if (show.setlistings.length === 0 && !hasRecording) return null;

  // The server drops untouched blank slots and remaps the encore position
  // (ShowsController#build_setlistings_attributes), so we send every slot.
  async function save(setlistings, encore) {
    await saveSetlist(show.id, setlistings, encore);
    setShow({ ...show, setlistings, encore });
    setEditing(false);
    setActiveTab("site");
  }

  if (editing) {
    return (
      <SetlistEditor
        show={show}
        allSongs={allSongs}
        onCancel={() => setEditing(false)}
        onSave={save}
      />
    );
  }

  const edit = () => setEditing(true);

  if (!hasRecording && !setlistfm) {
    return <SetlistDisplay show={show} signedIn={signedIn} onEdit={edit} />;
  }

  const hasOwnSetlist = displayTracks(show.setlistings, show.encore).tracks.length > 0;
  const tabs = [];
  if (hasRecording) {
    // A music note while it plays, so you can find it from the other tabs.
    tabs.push({
      key: "recording",
      label: playing ? <>Recording <span aria-label="playing" role="img">🎵</span></> : "Recording",
    });
  }
  if (hasOwnSetlist) {
    tabs.push({ key: "site", label: "Setlist", ...(signedIn && { action: "edit", onAction: edit }) });
  }
  if (setlistfm) {
    tabs.push({ key: "setlistfm", label: setlistFmLabel(setlistfm) });
  }
  if (!hasOwnSetlist && signedIn) {
    tabs.push({ key: "add", label: "Add Setlist", onSelect: edit });
  }

  const active = tabs.some((tab) => tab.key === activeTab && !tab.onSelect) ? activeTab : tabs[0].key;

  return (
    <div>
      <SetlistTabs tabs={tabs} active={active} onSelect={setActiveTab} />
      {/* Stays mounted under the other tabs, so the music keeps playing
          while you read the setlist. */}
      {hasRecording && (
        <SetlistRecording recordings={recordings} hidden={active !== "recording"} onPlayingChange={onPlayingChange} />
      )}
      {active === "site" && <SetlistTracks show={show} />}
      {active === "setlistfm" && <SetlistFmTracks setlist={setlistfm} />}
    </div>
  );
}
