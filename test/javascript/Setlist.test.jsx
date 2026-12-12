import { afterEach, describe, expect, it, vi } from "vitest";
import { cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
import Setlist from "../../app/javascript/setlist/Setlist";

const songs = [ { id: 1, title: "Furr" }, { id: 2, title: "Black River Killer" } ];
const show = {
  id: 7,
  encore: 1,
  setlistings: [
    { id: 11, position: "1", song_id: 1, song: songs[0] },
    { id: 12, position: "2", song_id: 2, song: songs[1] },
    { id: "temp_1", position: "3", song_id: null, song: null },
  ],
};

afterEach(() => {
  cleanup();
  vi.unstubAllGlobals();
});

describe("Setlist", () => {
  it("shows the tracks and the encore to visitors", () => {
    render(<Setlist initialShow={show} allSongs={songs} signedIn={false} />);
    expect(screen.getByText("Furr")).toBeTruthy();
    expect(screen.getByText("Encore")).toBeTruthy();
    expect(screen.queryByText("Edit")).toBeNull();
  });

  it("lets a signed-in user pick a song and save", async () => {
    const fetchMock = vi.fn().mockResolvedValue({ ok: true, json: async () => ({ status: true }) });
    vi.stubGlobal("fetch", fetchMock);

    render(<Setlist initialShow={show} allSongs={songs} signedIn={true} />);
    fireEvent.click(screen.getByText("Edit"));

    const selects = screen.getAllByRole("combobox");
    expect(selects).toHaveLength(3);
    fireEvent.change(selects[2], { target: { value: "1" } });
    fireEvent.click(screen.getByText("Save Setlist"));

    await waitFor(() => expect(screen.getByText("Edit")).toBeTruthy());
    const [ url, options ] = fetchMock.mock.calls[0];
    expect(url).toBe("/shows/7");
    expect(options.method).toBe("PUT");
    const sent = JSON.parse(options.body).show;
    expect(sent.encore).toBe(1);
    expect(sent.setlistings[2]).toMatchObject({ id: "temp_1", song_id: 1 });
    expect(screen.getAllByText("Furr")).toHaveLength(2);
  });

  it("keeps the editor open and shows an error when saving fails", async () => {
    vi.stubGlobal("fetch", vi.fn().mockResolvedValue({
      ok: true,
      json: async () => ({ status: 422, errors: [ "Venue can't be blank" ] }),
    }));

    render(<Setlist initialShow={show} allSongs={songs} signedIn={true} />);
    fireEvent.click(screen.getByText("Edit"));
    fireEvent.click(screen.getByText("Save Setlist"));

    await waitFor(() => expect(screen.getByText(/Venue can't be blank/)).toBeTruthy());
    expect(screen.getByText("Save Setlist")).toBeTruthy();
  });
});

const setlistfm = {
  url: "https://www.setlist.fm/setlist/blitzen-trapper/2010/crystal.html",
  sets: [
    { name: null, encore: null, songs: [ { name: "Jolene", cover: "Dolly Parton" }, { name: "Wild Mountain Nation" } ] },
    { name: null, encore: 1, songs: [ { name: "Shine On" } ] },
  ],
};
const emptyShow = {
  id: 8,
  encore: 20,
  setlistings: [ { id: "temp_1", position: "1", song_id: null, song: null } ],
};

function stubSetlistFm(data = setlistfm) {
  const fetchMock = vi.fn().mockResolvedValue({ status: 200, json: async () => data });
  vi.stubGlobal("fetch", fetchMock);
  return fetchMock;
}

describe("Setlist with a setlist.fm setlist", () => {
  it("shows setlist.fm's setlist and an Add Setlist tab when we have none", async () => {
    const fetchMock = stubSetlistFm();
    render(<Setlist initialShow={emptyShow} allSongs={songs} signedIn={true} setlistfmUrl="/shows/8/setlistfm" />);

    await waitFor(() => expect(screen.getByText("Wild Mountain Nation")).toBeTruthy());
    expect(fetchMock.mock.calls[0][0]).toBe("/shows/8/setlistfm");
    const tabs = screen.getAllByRole("tab");
    expect(tabs.map((tab) => tab.textContent)).toEqual([ "Setlist (via setlist.fm)", "Add Setlist" ]);
    expect(screen.getByText(/Dolly Parton cover/)).toBeTruthy();
    expect(screen.getByText("Encore")).toBeTruthy();
    expect(screen.getByRole("link", { name: "setlist.fm" }).getAttribute("href")).toBe(setlistfm.url);

    fireEvent.click(screen.getByText("Add Setlist"));
    expect(screen.getByText("Save Setlist")).toBeTruthy();
  });

  it("hides Add Setlist from visitors", async () => {
    stubSetlistFm();
    render(<Setlist initialShow={emptyShow} allSongs={songs} signedIn={false} setlistfmUrl="/x" />);

    await waitFor(() => expect(screen.getByText("Wild Mountain Nation")).toBeTruthy());
    expect(screen.getAllByRole("tab").map((tab) => tab.textContent)).toEqual([ "Setlist (via setlist.fm)" ]);
  });

  it("shows our setlist first, with edit, and setlist.fm's in the second tab", async () => {
    stubSetlistFm();
    render(<Setlist initialShow={show} allSongs={songs} signedIn={true} setlistfmUrl="/x" />);

    await waitFor(() => expect(screen.getAllByRole("tab")).toHaveLength(2));
    expect(screen.getAllByRole("tab").map((tab) => tab.textContent)).toEqual([ "Setlist (edit)", "Setlist (via setlist.fm)" ]);
    expect(screen.getByText("Furr")).toBeTruthy();
    expect(screen.queryByText("Wild Mountain Nation")).toBeNull();

    fireEvent.click(screen.getAllByRole("tab")[1]);
    expect(screen.getByText("Wild Mountain Nation")).toBeTruthy();
    expect(screen.queryByText("Furr")).toBeNull();

    fireEvent.click(screen.getByText("edit"));
    expect(screen.getByText("Save Setlist")).toBeTruthy();
  });

  it("shows nothing for setlist.fm until its setlist has loaded", async () => {
    let respond;
    vi.stubGlobal("fetch", vi.fn(() => new Promise((resolve) => { respond = resolve; })));
    render(<Setlist initialShow={show} allSongs={songs} signedIn={true} setlistfmUrl="/x" />);

    expect(screen.queryByRole("tab")).toBeNull();
    expect(screen.queryByText(/setlist\.fm/)).toBeNull();
    expect(screen.getByText("Furr")).toBeTruthy();

    respond({ status: 200, json: async () => setlistfm });
    await waitFor(() => expect(screen.getAllByRole("tab")).toHaveLength(2));
    expect(screen.getAllByRole("tab")[0].getAttribute("aria-selected")).toBe("true");
  });

  it("shows no tabs when setlist.fm has nothing", async () => {
    vi.stubGlobal("fetch", vi.fn().mockResolvedValue({ status: 204 }));
    const { container } = render(<Setlist initialShow={emptyShow} allSongs={songs} signedIn={false} setlistfmUrl="/x" />);

    await waitFor(() => expect(screen.queryByRole("tab")).toBeNull());
    expect(container.textContent).toBe("");
  });

  it("keeps the plain header when setlist.fm has nothing", async () => {
    const fetchMock = vi.fn().mockResolvedValue({ status: 204 });
    vi.stubGlobal("fetch", fetchMock);
    render(<Setlist initialShow={show} allSongs={songs} signedIn={true} setlistfmUrl="/x" />);

    await waitFor(() => expect(fetchMock).toHaveBeenCalled());
    expect(screen.queryByRole("tab")).toBeNull();
    expect(screen.getByText("Edit")).toBeTruthy();
  });
});
