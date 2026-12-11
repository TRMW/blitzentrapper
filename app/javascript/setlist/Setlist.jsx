import { useEffect, useState } from "react";
import SetlistEditor from "./SetlistEditor";
import SetlistDisplay from "./SetlistDisplay";
import SetlistTabs from "./SetlistTabs";
import SetlistTracks from "./SetlistTracks";
import SetlistFmTracks from "./SetlistFmTracks";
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

// The show's setlist from setlist.fm, or null. It's loaded after the page
// so the page never waits on setlist.fm.
function useSetlistFm(url) {
  const [ setlist, setSetlist ] = useState(null);

  useEffect(() => {
    if (!url) return;
    let current = true;
    fetch(url, { headers: { "Accept": "application/json", "X-Requested-With": "XMLHttpRequest" } })
      .then((response) => (response.status === 200 ? response.json() : null))
      .then((data) => { if (current && data?.sets?.length) setSetlist(data); })
      .catch(() => {});
    return () => { current = false; };
  }, [ url ]);

  return setlist;
}

// Shows the setlist, and lets signed-in users switch to the editor. When
// setlist.fm also has a setlist for the show, the header becomes tabs:
// ours first ("Setlist (edit)"), then setlist.fm's. With only setlist.fm's,
// signed-in users get an "Add Setlist" tab that opens the editor.
export default function Setlist({ initialShow, allSongs, signedIn, setlistfmUrl }) {
  const [ show, setShow ] = useState(initialShow);
  const [ editing, setEditing ] = useState(false);
  const [ activeTab, setActiveTab ] = useState(null);
  const setlistfm = useSetlistFm(setlistfmUrl);

  if (show.setlistings.length === 0) return null;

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

  if (!setlistfm) {
    return <SetlistDisplay show={show} signedIn={signedIn} onEdit={edit} />;
  }

  const hasOwnSetlist = displayTracks(show.setlistings, show.encore).tracks.length > 0;
  const tabs = [];
  if (hasOwnSetlist) {
    tabs.push({ key: "site", label: "Setlist", ...(signedIn && { action: "edit", onAction: edit }) });
  }
  tabs.push({ key: "setlistfm", label: "Setlist (via setlist.fm)" });
  if (!hasOwnSetlist && signedIn) {
    tabs.push({ key: "add", label: "Add Setlist", onSelect: edit });
  }

  const active = tabs.some((tab) => tab.key === activeTab && !tab.onSelect) ? activeTab : tabs[0].key;

  return (
    <div>
      <SetlistTabs tabs={tabs} active={active} onSelect={setActiveTab} />
      {active === "site" ? <SetlistTracks show={show} /> : <SetlistFmTracks setlist={setlistfm} />}
    </div>
  );
}
