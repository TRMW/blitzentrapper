// The blocks the page editor offers (Puck component config). The public
// pages are rendered by the server from the same data
// (app/views/pages/blocks/_*.html.erb via PagesHelper), so each block's markup
// here must match its partial: same elements and pb-* classes.
import {
  ALIGN, VALIGN, SPACE, WIDTHS, SIZES, TEXT_SIZES, WEIGHTS, FONTS, YES_NO, MIN_HEIGHTS, PANELS, COLUMN_LAYOUTS,
  GRID_GAPS, BUTTON_STYLES, IMAGE_FITS, PLAYER_SIZES, VIDEO_FRAMES, PAGE_LAYOUTS,
  columnCount, youtubeId, spotifySrc, safeUrl, hexColor, imageSrc
} from "./options";
import { colorField, imageField } from "./fields";

function cls(...names) {
  return names.filter(Boolean).join(" ");
}

function cssVars(vars) {
  const style = {};
  Object.entries(vars).forEach(([name, value]) => {
    if (value) style[name] = value;
  });
  return style;
}

function cssUrl(url) {
  return url ? `url("${url.replace(/["\\\n]/g, "")}")` : undefined;
}

function RichText({ value, className, style }) {
  if (typeof value === "string") {
    return <div className={className} style={style} dangerouslySetInnerHTML={{ __html: value }} />;
  }
  return <div className={className} style={style}>{value}</div>;
}

function Placeholder({ children }) {
  return <div className="pb-placeholder">{children}</div>;
}

export function buildConfig({ uploadUrl, builtinImages }) {
  const image = (src) => imageSrc(src, builtinImages);

  return {
    categories: {
      layout: { title: "Layout", components: [ "Section", "Columns", "Grid", "Box", "Spacer", "Divider" ] },
      content: { title: "Content", components: [ "Heading", "Text", "Button", "Image", "Logo" ] },
      media: { title: "Media", components: [ "Video", "MusicPlayer" ] },
      site: { title: "From the site", components: [ "UpcomingShows" ] }
    },

    root: {
      fields: {
        title: { type: "text", label: "Page title (browser tab)" },
        layout: { type: "radio", label: "Layout", options: PAGE_LAYOUTS },
        showTitle: { type: "radio", label: "Show the title at the top (content panel layout)", options: YES_NO }
      },
      defaultProps: { title: "New page", layout: "panel", showTitle: true },
      // children: the page's top-level blocks (data.content).
      render: ({ title, layout, showTitle, children }) => {
        if (layout === "full") {
          return <main className="pb-page pb-page--full"><div className="pb-stack">{children}</div></main>;
        }
        // The forum's layout around the content panel, so the canvas looks like the page.
        return (
          <div className="site">
            <div className="container">
              <div className="content">
                <div className="pb-page pb-page--panel">
                  {showTitle && title ? <h1 className="pb-page__title">{title}</h1> : null}
                  <div className="pb-stack">{children}</div>
                </div>
              </div>
            </div>
          </div>
        );
      }
    },

    components: {
      Section: {
        label: "Section",
        fields: {
          backgroundColor: colorField("Background color"),
          backgroundImage: imageField("Background image", uploadUrl, builtinImages),
          textColor: colorField("Text color"),
          panel: { type: "select", label: "Panel behind the content", options: PANELS },
          width: { type: "select", label: "Content width", options: WIDTHS },
          padding: { type: "select", label: "Padding", options: SPACE },
          minHeight: { type: "select", label: "Height", options: MIN_HEIGHTS },
          align: { type: "radio", label: "Text alignment", options: ALIGN },
          content: { type: "slot" }
        },
        defaultProps: {
          backgroundColor: "", backgroundImage: "", textColor: "", panel: "none", width: "normal", padding: "large",
          minHeight: "none", align: "left", content: []
        },
        render: ({ backgroundColor, backgroundImage, textColor, panel, width, padding, minHeight, align, content: Content }) => (
          <section className={cls("pb-section", `pb-pad-${padding}`, `pb-min-${minHeight}`)}
                   style={cssVars({ "--pb-bg": hexColor(backgroundColor), "--pb-bg-image": cssUrl(image(backgroundImage)),
                                    "--pb-color": hexColor(textColor) })}>
            <div className={cls("pb-section__inner", `pb-width-${width}`, `pb-panel-${panel}`, `pb-align-${align}`)}>
              <Content className="pb-stack" />
            </div>
          </section>
        )
      },

      Columns: {
        label: "Columns",
        fields: {
          layout: { type: "select", label: "Columns", options: COLUMN_LAYOUTS },
          gap: { type: "select", label: "Space between", options: SPACE },
          valign: { type: "radio", label: "Line up", options: VALIGN },
          column1: { type: "slot" },
          column2: { type: "slot" },
          column3: { type: "slot" },
          column4: { type: "slot" }
        },
        defaultProps: { layout: "1-1", gap: "medium", valign: "start", column1: [], column2: [], column3: [], column4: [] },
        render: ({ layout, gap, valign, column1: C1, column2: C2, column3: C3, column4: C4 }) => {
          const columns = [ C1, C2, C3, C4 ].slice(0, columnCount(layout));
          return (
            <div className={cls("pb-columns", `pb-columns--${layout}`, `pb-gap-${gap}`, `pb-valign-${valign}`)}>
              {columns.map((Column, index) => <Column key={index} className="pb-stack" />)}
            </div>
          );
        }
      },

      Grid: {
        label: "Grid of boxes",
        fields: {
          columns: { type: "select", label: "Columns", options: [ 1, 2, 3, 4 ].map((n) => ({ label: String(n), value: n })) },
          gap: { type: "select", label: "Between boxes", options: GRID_GAPS },
          lineColor: colorField("Line color"),
          cellHeight: { type: "select", label: "Box height", options: MIN_HEIGHTS.filter((o) => o.value !== "screen") },
          items: { type: "slot", allow: [ "Box" ] }
        },
        defaultProps: { columns: 2, gap: "lines", lineColor: "#333333", cellHeight: "medium", items: [] },
        render: ({ columns, gap, lineColor, cellHeight, items: Items }) => (
          <Items className={cls("pb-grid", `pb-grid--cols-${columns}`, `pb-grid--gap-${gap}`, `pb-cell-${cellHeight}`)}
                 style={cssVars({ "--pb-line": hexColor(lineColor) })} />
        )
      },

      Box: {
        label: "Box",
        inline: true,
        fields: {
          backgroundColor: colorField("Background color"),
          textColor: colorField("Text color"),
          align: { type: "radio", label: "Text alignment", options: ALIGN },
          valign: { type: "radio", label: "Line up", options: VALIGN },
          padding: { type: "select", label: "Padding", options: SPACE },
          wide: { type: "radio", label: "Span the whole row (in a grid)", options: YES_NO },
          content: { type: "slot" }
        },
        defaultProps: { backgroundColor: "#ffffff", textColor: "", align: "center", valign: "center", padding: "medium", wide: false, content: [] },
        render: ({ backgroundColor, textColor, align, valign, padding, wide, content: Content, puck }) => (
          <div ref={puck.dragRef}
               className={cls("pb-box", `pb-pad-${padding}`, `pb-valign-${valign}`, `pb-align-${align}`, wide && "pb-box--wide")}
               style={cssVars({ "--pb-bg": hexColor(backgroundColor), "--pb-color": hexColor(textColor) })}>
            <Content className="pb-stack" />
          </div>
        )
      },

      Heading: {
        label: "Heading",
        fields: {
          text: { type: "text", label: "Text", contentEditable: true },
          level: { type: "select", label: "Level", options: [ { label: "Page title (h1)", value: "h1" }, { label: "Heading (h2)", value: "h2" }, { label: "Subheading (h3)", value: "h3" } ] },
          size: { type: "select", label: "Size", options: SIZES },
          font: { type: "radio", label: "Font", options: FONTS },
          weight: { type: "select", label: "Weight", options: WEIGHTS },
          italic: { type: "radio", label: "Italic", options: YES_NO },
          align: { type: "radio", label: "Alignment", options: ALIGN },
          color: colorField("Color")
        },
        defaultProps: { text: "Heading", level: "h2", size: "large", font: "heading", weight: "regular", italic: false, align: "left", color: "" },
        render: ({ text, level, size, font, weight, italic, align, color }) => {
          const Tag = [ "h1", "h2", "h3" ].includes(level) ? level : "h2";
          return (
            <Tag className={cls("pb-heading", `pb-size-${size}`, `pb-font-${font}`, `pb-weight-${weight}`, `pb-align-${align}`, italic && "pb-italic")}
                 style={cssVars({ color: hexColor(color) })}>{text}</Tag>
          );
        }
      },

      Text: {
        label: "Text",
        fields: {
          text: { type: "richtext", label: "Text", contentEditable: true },
          size: { type: "select", label: "Size", options: TEXT_SIZES },
          italic: { type: "radio", label: "Italic", options: YES_NO },
          bold: { type: "radio", label: "Bold", options: YES_NO },
          align: { type: "radio", label: "Alignment", options: ALIGN },
          color: colorField("Color")
        },
        defaultProps: { text: "<p>Some text</p>", size: "normal", italic: false, bold: false, align: "left", color: "" },
        render: ({ text, size, italic, bold, align, color }) => (
          <RichText value={text} className={cls("pb-text", `pb-text-${size}`, `pb-align-${align}`, italic && "pb-italic", bold && "pb-bold")}
                    style={cssVars({ color: hexColor(color) })} />
        )
      },

      Button: {
        label: "Button",
        fields: {
          label: { type: "text", label: "Label", contentEditable: true },
          url: { type: "text", label: "Link (https://…, /page, mailto:…)" },
          style: { type: "select", label: "Style", options: BUTTON_STYLES },
          align: { type: "radio", label: "Alignment", options: ALIGN },
          newTab: { type: "radio", label: "Open in a new tab", options: YES_NO }
        },
        defaultProps: { label: "Button", url: "/", style: "filled", align: "left", newTab: false },
        render: ({ label, url, style, align, newTab }) => (
          <div className={cls("pb-button-row", `pb-align-${align}`)}>
            <a className={cls("pb-button", `pb-button--${style}`, style === "filled" && "button", style === "nav" && "site-nav__link")}
               href={safeUrl(url)} target={newTab ? "_blank" : undefined} rel={newTab ? "noopener noreferrer" : undefined}
               onClick={(event) => event.preventDefault()}>{label}</a>
          </div>
        )
      },

      Image: {
        label: "Image",
        // No wrapper div in the editor, so a cropped image can fill its box.
        inline: true,
        fields: {
          src: imageField("Image", uploadUrl, builtinImages),
          alt: { type: "text", label: "Description (for screen readers)" },
          url: { type: "text", label: "Link (optional)" },
          fit: { type: "select", label: "Size", options: IMAGE_FITS },
          maxWidth: { type: "number", label: "Largest width in pixels (natural size; blank for any)", min: 0 },
          align: { type: "radio", label: "Alignment", options: ALIGN }
        },
        defaultProps: { src: "", alt: "", url: "", fit: "natural", maxWidth: null, align: "center" },
        render: ({ src, alt, url, fit, maxWidth, align, puck }) => {
          if (!image(src)) return <div ref={puck.dragRef}><Placeholder>Choose an image</Placeholder></div>;
          const img = <img className="pb-image__img" src={image(src)} alt={alt || ""} />;
          return (
            <figure ref={puck.dragRef} className={cls("pb-image", `pb-fit-${fit}`, `pb-align-${align}`)}
                    style={cssVars({ "--pb-image-width": maxWidth ? `${maxWidth}px` : undefined })}>
              {safeUrl(url) ? <a href={url} onClick={(event) => event.preventDefault()}>{img}</a> : img}
            </figure>
          );
        }
      },

      Logo: {
        label: "Band logo",
        fields: {
          maxWidth: { type: "number", label: "Width in pixels", min: 40 },
          align: { type: "radio", label: "Alignment", options: ALIGN }
        },
        defaultProps: { maxWidth: 380, align: "center" },
        render: ({ maxWidth, align, puck }) => (
          <div className={cls("pb-logo", `pb-align-${align}`)}>
            <img className="pb-logo__image" src={puck.metadata.logoUrl} alt="Blitzen Trapper"
                 style={cssVars({ maxWidth: maxWidth ? `${maxWidth}px` : undefined })} />
          </div>
        )
      },

      Video: {
        label: "YouTube video",
        fields: {
          url: { type: "text", label: "YouTube link" },
          frame: { type: "radio", label: "Frame", options: VIDEO_FRAMES }
        },
        defaultProps: { url: "", frame: "accent" },
        render: ({ url, frame }) => {
          const id = youtubeId(url);
          if (!id) return <Placeholder>Paste a YouTube link</Placeholder>;
          return (
            <div className={cls("pb-video", `pb-video--${frame}`)}>
              <iframe src={`https://www.youtube-nocookie.com/embed/${id}`} title="YouTube video" loading="lazy"
                      allow="encrypted-media; picture-in-picture; fullscreen" allowFullScreen />
            </div>
          );
        }
      },

      MusicPlayer: {
        label: "Spotify player",
        fields: {
          url: { type: "text", label: "Spotify link (track, album or playlist)" },
          size: { type: "radio", label: "Size", options: PLAYER_SIZES }
        },
        defaultProps: { url: "", size: "compact" },
        render: ({ url, size }) => {
          const src = spotifySrc(url);
          if (!src) return <Placeholder>Paste a Spotify link</Placeholder>;
          return (
            <iframe className={cls("pb-player", `pb-player--${size}`)} src={src} title="Spotify player" loading="lazy"
                    allow="encrypted-media; clipboard-write; fullscreen; picture-in-picture" />
          );
        }
      },

      UpcomingShows: {
        label: "Upcoming shows",
        fields: {
          heading: { type: "text", label: "Heading", contentEditable: true },
          count: { type: "number", label: "How many", min: 1, max: 20 },
          showAllLink: { type: "radio", label: "Link to all shows", options: YES_NO }
        },
        defaultProps: { heading: "Upcoming shows", count: 3, showAllLink: true },
        render: ({ heading, count, showAllLink, puck }) => {
          const shows = (puck.metadata.shows || []).slice(0, Math.max(1, Math.min(20, count || 3)));
          return (
            <div className="pb-shows">
              {heading ? <h2 className="pb-shows__heading">{heading}</h2> : null}
              {shows.length ? (
                <ul className="pb-shows__list">
                  {shows.map((show) => (
                    <li className="pb-show" key={show.id}>
                      <span className="pb-show__date">{show.date}</span>
                      <a className="pb-show__venue" href={show.url} onClick={(event) => event.preventDefault()}>{show.venue}</a>
                      <span className="pb-show__city">{show.city}</span>
                    </li>
                  ))}
                </ul>
              ) : <p className="pb-shows__empty">No shows announced right now.</p>}
              {showAllLink ? <a className="site-nav__link" href="/shows" onClick={(event) => event.preventDefault()}>All shows</a> : null}
            </div>
          );
        }
      },

      Spacer: {
        label: "Space",
        fields: { size: { type: "select", label: "Height", options: SPACE.filter((o) => o.value !== "none") } },
        defaultProps: { size: "medium" },
        render: ({ size }) => <div className={cls("pb-spacer", `pb-spacer--${size}`)} />
      },

      Divider: {
        label: "Line",
        fields: { color: colorField("Color") },
        defaultProps: { color: "" },
        render: ({ color }) => <hr className="pb-divider" style={cssVars({ borderColor: hexColor(color) })} />
      }
    }
  };
}
