import { useEffect, useRef, useState } from "react";

// A show's recording from the Internet Archive, in the setlist's Recording
// tab. It plays the Archive's MP3s of each track in our own player, so
// nothing is picked until you press play. With more than one recording of
// the show, buttons above the player switch between them, best source first
// (the server's order). Each recording is
// { id, label, tracks: [{ title, length, url }], embedUrl, detailsUrl,
//   credit, photos: [{ thumbUrl, url }], hideUrl? }; hideUrl is only sent
// to admins. Photos the taper uploaded show as small pictures under the
// player, each opening the full photo on the Archive. A recording whose
// tracks haven't been synced yet falls back to the Archive's own player.
// onPlayingChange(playing) tells the tabs when music starts and stops.
export default function SetlistRecording({ recordings, hidden, onPlayingChange }) {
  const [ currentId, setCurrentId ] = useState(recordings[0].id);
  const current = recordings.find((recording) => recording.id === currentId) || recordings[0];

  return (
    <div className="setlist__recording" role="tabpanel" hidden={hidden}>
      {recordings.length > 1 && (
        <div className="setlist__recording__sources" role="group" aria-label="Recordings of this show">
          {recordings.map((recording) => (
            <button
              key={recording.id}
              type="button"
              className={[
                "setlist__recording__source",
                recording.id === current.id && "setlist__recording__source--active",
              ].filter(Boolean).join(" ")}
              aria-pressed={recording.id === current.id}
              onClick={() => setCurrentId(recording.id)}
            >
              {recording.label}
            </button>
          ))}
        </div>
      )}
      {current.tracks?.length > 0 ? (
        <RecordingPlayer key={current.id} recording={current} onPlayingChange={onPlayingChange} />
      ) : (
        <>
          <iframe
            key={current.id}
            className="setlist__recording__embed"
            title={`${current.label} recording`}
            src={current.embedUrl}
            allow="autoplay; fullscreen"
          />
          <RecordingPhotos photos={current.photos} />
        </>
      )}
      <div className="setlist__recording__footer">
        {current.credit && <div className="setlist__recording__credit">{current.credit}</div>}
        <a href={current.detailsUrl} target="_blank" rel="noopener noreferrer">
          Download or stream at the Internet Archive
        </a>
        {current.hideUrl && <HideButton url={current.hideUrl} />}
      </div>
    </div>
  );
}

// Back, play/pause and forward buttons and a seek bar, over the track list.
// Picking a track plays it, and each track runs into the next.
export function RecordingPlayer({ recording, onPlayingChange }) {
  const { tracks } = recording;
  const audio = useRef(null);
  const [ index, setIndex ] = useState(null);
  const [ playing, setPlaying ] = useState(false);
  const [ time, setTime ] = useState(0);
  const [ duration, setDuration ] = useState(null);

  // Stop when the player goes away (another recording picked).
  useEffect(() => () => audio.current?.pause(), []);

  useEffect(() => {
    onPlayingChange?.(playing);
  }, [ playing, onPlayingChange ]);
  useEffect(() => () => onPlayingChange?.(false), [ onPlayingChange ]);

  // Called from a click, so browsers let it start playing.
  const playTrack = (i) => {
    const element = audio.current;
    setIndex(i);
    setTime(0);
    setDuration(tracks[i].length || null);
    element.src = tracks[i].url;
    element.play()?.catch(() => setPlaying(false));
  };

  const togglePlay = () => {
    const element = audio.current;
    if (index === null) return playTrack(0);
    if (element.paused) element.play()?.catch(() => setPlaying(false));
    else element.pause();
  };

  // Like most players: back to the start of the track if it's been going a
  // few seconds, otherwise the track before.
  const back = () => {
    if (index === null) return;
    if (audio.current.currentTime > 3 || index === 0) {
      audio.current.currentTime = 0;
      setTime(0);
    } else {
      playTrack(index - 1);
    }
  };

  const forward = () => {
    if (index !== null && index + 1 < tracks.length) playTrack(index + 1);
  };

  const track = index === null ? null : tracks[index];

  return (
    <div className="setlist__player">
      <audio
        ref={audio}
        preload="none"
        onPlay={() => setPlaying(true)}
        onPause={() => setPlaying(false)}
        onTimeUpdate={(event) => setTime(event.currentTarget.currentTime)}
        onLoadedMetadata={(event) => {
          if (Number.isFinite(event.currentTarget.duration)) setDuration(event.currentTarget.duration);
        }}
        onEnded={() => (index + 1 < tracks.length ? playTrack(index + 1) : setPlaying(false))}
      />
      <div className="setlist__player__controls">
        <div className="setlist__player__buttons">
          <button
            type="button"
            className="setlist__player__button"
            aria-label="Previous track"
            disabled={index === null}
            onClick={back}
          >
            <Icon name="back" />
          </button>
          <button
            type="button"
            className="setlist__player__button setlist__player__play"
            aria-label={playing ? "Pause" : "Play"}
            onClick={togglePlay}
          >
            <Icon name={playing ? "pause" : "play"} />
          </button>
          <button
            type="button"
            className="setlist__player__button"
            aria-label="Next track"
            disabled={index === null || index + 1 >= tracks.length}
            onClick={forward}
          >
            <Icon name="forward" />
          </button>
        </div>
        <div className="setlist__player__now">
          <div className="setlist__player__title">{track ? track.title : `${tracks.length} tracks`}</div>
          <input
            type="range"
            className="setlist__player__seek"
            aria-label="Position in the track"
            min={0}
            max={duration || 0}
            step={1}
            value={Math.min(time, duration || 0)}
            disabled={!track || !duration}
            onChange={(event) => {
              audio.current.currentTime = Number(event.target.value);
              setTime(Number(event.target.value));
            }}
          />
        </div>
        <div className="setlist__player__time">
          {track ? `${formatTime(time)} / ${formatTime(duration)}` : formatTime(totalLength(tracks))}
        </div>
      </div>
      <RecordingPhotos photos={recording.photos} />
      <ol className="setlist__player__tracks">
        {tracks.map((t, i) => (
          <li key={t.url}>
            <button
              type="button"
              className={[
                "setlist__player__track",
                i === index && "setlist__player__track--current",
              ].filter(Boolean).join(" ")}
              aria-current={i === index || undefined}
              onClick={() => playTrack(i)}
            >
              <span className="setlist__track__position">{i + 1}.</span>
              <span className="setlist__player__track__title">{t.title}</span>
              <span className="setlist__player__track__length">{formatTime(t.length)}</span>
            </button>
          </li>
        ))}
      </ol>
    </div>
  );
}

// The taper's photos, small. Each opens the full one (often several MB) on
// the Archive, so the page only loads the Archive's thumbnails. The Archive
// doesn't tell us their sizes, so each shows as a fixed square (cropped to
// fit in setlist.scss) that holds its place while the picture loads.
const PHOTO_SIZE = 80;
function RecordingPhotos({ photos }) {
  if (!photos?.length) return null;

  return (
    <ul className="setlist__recording__photos" aria-label="Photos from the recording">
      {photos.map((photo, i) => (
        <li key={photo.url}>
          <a href={photo.url} target="_blank" rel="noopener noreferrer">
            <img
              src={photo.thumbUrl}
              alt={`Photo ${i + 1} of ${photos.length}`}
              width={PHOTO_SIZE}
              height={PHOTO_SIZE}
              loading="lazy"
            />
          </a>
        </li>
      ))}
    </ul>
  );
}

// Solid black player icons, drawn in currentColor.
const ICON_PATHS = {
  play: "M5 3l9 5-9 5z",
  pause: "M4 3h3v10H4zM9 3h3v10H9z",
  back: "M3 3h2v10H3zM13 3v10L6 8z",
  forward: "M11 3h2v10h-2zM3 3v10l7-5z",
};

function Icon({ name }) {
  return (
    <svg className="setlist__player__icon" viewBox="0 0 16 16" aria-hidden="true" focusable="false">
      <path d={ICON_PATHS[name]} fill="currentColor" />
    </svg>
  );
}

// 362 → "6:02"; 4000 → "1:06:40"; nothing → "".
export function formatTime(seconds) {
  if (seconds === null || seconds === undefined || !Number.isFinite(seconds)) return "";
  const total = Math.floor(seconds);
  const h = Math.floor(total / 3600);
  const m = Math.floor((total % 3600) / 60);
  const s = String(total % 60).padStart(2, "0");
  return h > 0 ? `${h}:${String(m).padStart(2, "0")}:${s}` : `${m}:${s}`;
}

function totalLength(tracks) {
  if (tracks.some((t) => !t.length)) return null;
  return tracks.reduce((sum, t) => sum + t.length, 0);
}

// An admin's button to take a recording off the show page
// (Shows::RecordingsController#hide).
function HideButton({ url }) {
  const csrfToken = document.querySelector("meta[name=csrf-token]")?.content;
  return (
    <form
      className="setlist__recording__hide"
      method="post"
      action={url}
      onSubmit={(event) => {
        if (!window.confirm("Hide this recording from the show page?")) event.preventDefault();
      }}
    >
      <input type="hidden" name="_method" value="patch" />
      {csrfToken && <input type="hidden" name="authenticity_token" value={csrfToken} />}
      <button type="submit">Hide</button>
    </form>
  );
}
