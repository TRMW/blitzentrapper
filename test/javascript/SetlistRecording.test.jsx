import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import Setlist from "../../app/javascript/setlist/Setlist";
import SetlistRecording, { formatTime } from "../../app/javascript/setlist/SetlistRecording";

const show = {
  id: 7,
  encore: null,
  setlistings: [ { id: 11, position: "1", song_id: 1, song: { id: 1, title: "Furr" } } ],
};
const matrix = {
  id: 1,
  label: "Matrix · Ann",
  tracks: [
    { title: "Intro", length: 38, url: "https://archive.org/download/mtx/01.mp3" },
    { title: "Black River Killer", length: 243, url: "https://archive.org/download/mtx/02.mp3" },
  ],
  embedUrl: "https://archive.org/embed/mtx?playlist=1",
  detailsUrl: "https://archive.org/details/mtx",
  credit: "Recorded by Ann",
};
const audience = { ...matrix, id: 2, label: "Audience", tracks: [], detailsUrl: "https://archive.org/details/aud", credit: null };

beforeEach(() => {
  // happy-dom has no media playback.
  vi.spyOn(window.HTMLMediaElement.prototype, "play").mockImplementation(function () {
    this.dispatchEvent(new Event("play"));
    return Promise.resolve();
  });
  vi.spyOn(window.HTMLMediaElement.prototype, "pause").mockImplementation(function () {
    this.dispatchEvent(new Event("pause"));
  });
});

afterEach(() => {
  cleanup();
  vi.restoreAllMocks();
});

describe("Setlist with a recording", () => {
  it("puts a Recording tab first and opens on it", () => {
    render(<Setlist initialShow={show} allSongs={[]} signedIn={false} recordings={[ matrix ]} />);

    const tabs = screen.getAllByRole("tab");
    expect(tabs.map((tab) => tab.textContent)).toEqual([ "Recording", "Setlist" ]);
    expect(tabs[0].getAttribute("aria-selected")).toBe("true");
    expect(screen.getByText("Black River Killer")).toBeTruthy();
  });

  it("keeps the player when you switch to the setlist", () => {
    const { container } = render(
      <Setlist initialShow={show} allSongs={[]} signedIn={true} recordings={[ matrix ]} />,
    );

    fireEvent.click(screen.getAllByRole("tab")[1]);

    expect(screen.getByText("Furr")).toBeTruthy();
    expect(container.querySelector(".setlist__recording").hidden).toBe(true);
    expect(container.querySelector("audio")).toBeTruthy();
  });

  it("puts a music note on the Recording tab while it plays", () => {
    const { container } = render(
      <Setlist initialShow={show} allSongs={[]} signedIn={false} recordings={[ matrix ]} />,
    );

    fireEvent.click(screen.getByLabelText("Play"));
    expect(screen.getAllByRole("tab")[0].textContent).toBe("Recording 🎵");

    fireEvent(container.querySelector("audio"), new Event("pause"));
    expect(screen.getAllByRole("tab")[0].textContent).toBe("Recording");
  });

  it("shows a recording even when the show has no setlist", () => {
    render(<Setlist initialShow={{ ...show, setlistings: [] }} allSongs={[]} signedIn={true} recordings={[ matrix ]} />);

    expect(screen.getAllByRole("tab").map((tab) => tab.textContent)).toEqual([ "Recording", "Add Setlist" ]);
  });
});

describe("SetlistRecording", () => {
  it("picks no track until you press play", () => {
    const { container } = render(<SetlistRecording recordings={[ matrix ]} />);

    expect(container.querySelector(".setlist__player__track--current")).toBeNull();
    expect(screen.getByText("2 tracks")).toBeTruthy();
    expect(screen.getByText("4:41")).toBeTruthy();

    fireEvent.click(screen.getByLabelText("Play"));

    expect(container.querySelector(".setlist__player__track--current").textContent).toContain("Intro");
    expect(container.querySelector("audio").getAttribute("src")).toBe(matrix.tracks[0].url);
    expect(screen.getByLabelText("Pause")).toBeTruthy();
  });

  it("plays the track you pick, then the next one", () => {
    const { container } = render(<SetlistRecording recordings={[ matrix ]} />);
    const audio = container.querySelector("audio");

    fireEvent.click(screen.getByText("Intro"));
    fireEvent(audio, new Event("ended"));

    expect(audio.getAttribute("src")).toBe(matrix.tracks[1].url);
    expect(container.querySelector(".setlist__player__track--current").textContent).toContain("Black River Killer");
  });

  it("skips forward and back between tracks", () => {
    const { container } = render(<SetlistRecording recordings={[ matrix ]} />);
    const audio = container.querySelector("audio");
    const back = screen.getByLabelText("Previous track");
    const forward = screen.getByLabelText("Next track");

    expect(back.disabled).toBe(true);
    expect(forward.disabled).toBe(true);

    fireEvent.click(screen.getByLabelText("Play"));
    fireEvent.click(forward);
    expect(audio.getAttribute("src")).toBe(matrix.tracks[1].url);
    expect(forward.disabled).toBe(true);

    fireEvent.click(back);
    expect(audio.getAttribute("src")).toBe(matrix.tracks[0].url);
  });

  it("goes back to the start of a track that has been playing a while", () => {
    const { container } = render(<SetlistRecording recordings={[ matrix ]} />);
    const audio = container.querySelector("audio");

    fireEvent.click(screen.getByText("Black River Killer"));
    audio.currentTime = 30;
    fireEvent.click(screen.getByLabelText("Previous track"));

    expect(audio.getAttribute("src")).toBe(matrix.tracks[1].url);
    expect(audio.currentTime).toBe(0);
  });

  it("switches recordings, falling back to the Archive's player without tracks", () => {
    const { container } = render(<SetlistRecording recordings={[ matrix, audience ]} />);

    fireEvent.click(screen.getByText("Audience"));

    expect(container.querySelector("audio")).toBeNull();
    expect(container.querySelector(".setlist__recording__embed")).toBeTruthy();
    expect(screen.getByText("Download or stream at the Internet Archive").getAttribute("href"))
      .toBe("https://archive.org/details/aud");
  });

  it("shows the taper's photos as thumbnails that open the full photo", () => {
    const photos = [
      { thumbUrl: "https://archive.org/download/mtx/a_thumb.jpg", url: "https://archive.org/download/mtx/a.JPG" },
      { thumbUrl: "https://archive.org/download/mtx/b_thumb.jpg", url: "https://archive.org/download/mtx/b.JPG" },
    ];
    render(<SetlistRecording recordings={[ { ...matrix, photos } ]} />);

    const images = screen.getAllByRole("img");
    expect(images.map((img) => img.getAttribute("src"))).toEqual(photos.map((photo) => photo.thumbUrl));
    expect(images.map((img) => img.closest("a").getAttribute("href"))).toEqual(photos.map((photo) => photo.url));
    expect(images[0].getAttribute("alt")).toBe("Photo 1 of 2");
  });

  it("gives each photo a size so it holds its place while loading", () => {
    const photos = [ { thumbUrl: "https://archive.org/download/mtx/a_thumb.jpg", url: "https://archive.org/download/mtx/a.JPG" } ];
    render(<SetlistRecording recordings={[ { ...matrix, photos } ]} />);

    const image = screen.getByRole("img");
    expect(image.getAttribute("width")).toBe("80");
    expect(image.getAttribute("height")).toBe("80");
  });

  it("puts the photos between the play controls and the track list", () => {
    const photos = [ { thumbUrl: "https://archive.org/download/mtx/a_thumb.jpg", url: "https://archive.org/download/mtx/a.JPG" } ];
    const { container } = render(<SetlistRecording recordings={[ { ...matrix, photos } ]} />);

    const row = container.querySelector(".setlist__recording__photos");
    expect(row.previousElementSibling.className).toBe("setlist__player__controls");
    expect(row.nextElementSibling.className).toBe("setlist__player__tracks");
  });

  it("keeps one player when a recording with photos renders again", () => {
    const photos = [ { thumbUrl: "https://archive.org/download/mtx/a_thumb.jpg", url: "https://archive.org/download/mtx/a.JPG" } ];
    const { container, rerender } = render(<SetlistRecording recordings={[ { ...matrix, photos } ]} />);
    rerender(<SetlistRecording recordings={[ { ...matrix, photos } ]} hidden />);
    rerender(<SetlistRecording recordings={[ { ...matrix, photos } ]} />);

    expect(container.querySelectorAll(".setlist__player")).toHaveLength(1);
    expect(container.querySelectorAll(".setlist__player__tracks")).toHaveLength(1);
  });

  it("shows photos under the Archive's player when a recording has no tracks", () => {
    const photos = [ { thumbUrl: "https://archive.org/download/aud/a_thumb.jpg", url: "https://archive.org/download/aud/a.JPG" } ];
    const { container } = render(<SetlistRecording recordings={[ { ...audience, photos } ]} />);

    const row = container.querySelector(".setlist__recording__photos");
    expect(row.previousElementSibling.className).toBe("setlist__recording__embed");
  });

  it("shows no photo row for a recording without photos", () => {
    const { container } = render(<SetlistRecording recordings={[ { ...matrix, photos: [] } ]} />);

    expect(container.querySelector(".setlist__recording__photos")).toBeNull();
  });
});

describe("formatTime", () => {
  it("formats minutes and hours", () => {
    expect(formatTime(362)).toBe("6:02");
    expect(formatTime(4000)).toBe("1:06:40");
    expect(formatTime(null)).toBe("");
  });
});
