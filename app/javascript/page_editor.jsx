// Entry point for the page editor at /admin/pages/:slug/edit
// (app/views/pages/edit.html.erb): Puck, with the blocks in pages/config.jsx.
// esbuild bundles it into app/assets/builds/page_editor.js (and .css).
import { createRoot } from "react-dom/client";
import { useEffect, useState } from "react";
import { Puck, useGetPuck } from "@puckeditor/core";
import "@puckeditor/core/puck.css";
import "./pages/editor.css";
import { buildConfig } from "./pages/config";

const VIEWPORTS = [
  { width: 390, height: "auto", label: "Phone", icon: "Smartphone" },
  { width: 820, height: "auto", label: "Tablet", icon: "Tablet" },
  { width: 1280, height: "auto", label: "Desktop", icon: "Monitor" }
];

// The canvas is an iframe: give it the site's stylesheets, fonts and
// design settings, so blocks look the way they will on the page.
function SiteStyles({ document: doc, styles, children }) {
  useEffect(() => {
    if (!doc) return;
    const added = [];
    styles.links.forEach((href) => {
      const link = doc.createElement("link");
      link.rel = "stylesheet";
      link.href = href;
      doc.head.appendChild(link);
      added.push(link);
    });
    styles.inline.forEach((css) => {
      const style = doc.createElement("style");
      style.textContent = css;
      doc.head.appendChild(style);
      added.push(style);
    });
    doc.body.classList.add("page-editor-canvas");
    return () => added.forEach((el) => el.remove());
  }, [doc, styles]);
  return children;
}

// Opens the page as it would look with the editor's unsaved changes, with
// the site's header and nav, in a new tab: the server renders the data it's
// sent (PagesController#preview) and saves nothing.
function PreviewButton({ url }) {
  const getPuck = useGetPuck();

  function preview() {
    const form = document.createElement("form");
    form.method = "post";
    form.action = url;
    form.target = "_blank";
    const fields = {
      authenticity_token: document.querySelector('meta[name="csrf-token"]')?.content || "",
      data: JSON.stringify(getPuck().appState.data)
    };
    Object.entries(fields).forEach(([name, value]) => {
      const input = document.createElement("input");
      input.type = "hidden";
      input.name = name;
      input.value = value;
      form.appendChild(input);
    });
    document.body.appendChild(form);
    form.submit();
    form.remove();
  }

  return <button type="button" className="page-editor-preview" onClick={preview}>Preview</button>;
}

function Editor({ settings }) {
  const [config] = useState(() => buildConfig({ uploadUrl: settings.uploadUrl, builtinImages: settings.builtinImages }));
  const [status, setStatus] = useState(null);
  // Changes made since the page was opened or last published.
  const [unpublished, setUnpublished] = useState(false);

  // Close: back to the pages list, checking first if that would drop changes.
  function close() {
    if (unpublished && !window.confirm("Leave without publishing? Your changes will be lost.")) return;
    setUnpublished(false);
    window.location.href = settings.pagesUrl;
  }

  async function publish(data) {
    setStatus("Saving…");
    try {
      const response = await fetch(settings.saveUrl, {
        method: "PATCH",
        credentials: "same-origin",
        headers: {
          "Content-Type": "application/json", Accept: "application/json",
          "X-CSRF-Token": document.querySelector('meta[name="csrf-token"]')?.content
        },
        body: JSON.stringify({ data })
      });
      const json = await response.json().catch(() => ({}));
      if (!response.ok) throw new Error(json.error || `Couldn't save (${response.status})`);
      setStatus("Published");
      setUnpublished(false);
    } catch (error) {
      setStatus(error.message);
    }
  }

  return (
    <Puck
      config={config}
      data={settings.data}
      metadata={settings.metadata}
      onPublish={publish}
      onChange={() => {
        setUnpublished(true);
        setStatus((current) => (current === "Published" ? null : current));
      }}
      headerTitle={settings.title}
      headerPath={settings.path}
      viewports={VIEWPORTS}
      iframe={{ enabled: true, syncHostStyles: false }}
      overrides={{
        iframe: ({ children, document: doc }) => <SiteStyles document={doc} styles={settings.canvasStyles}>{children}</SiteStyles>,
        headerActions: ({ children }) => (
          <div className="page-editor-actions">
            {status ? <span className="page-editor-status">{status}</span> : null}
            <PreviewButton url={settings.previewUrl} />
            {children}
            <button type="button" className="page-editor-close" onClick={close}
                    title="Close without publishing" aria-label="Close without publishing">
              <svg width="14" height="14" viewBox="0 0 14 14" aria-hidden="true">
                <path d="M1 1l12 12M13 1L1 13" stroke="currentColor" strokeWidth="2" strokeLinecap="round" />
              </svg>
            </button>
          </div>
        )
      }}
    />
  );
}

function mount() {
  const container = document.getElementById("page-editor");
  if (!container) return;
  const settings = JSON.parse(document.getElementById("page-editor-settings").textContent);
  createRoot(container).render(<Editor settings={settings} />);
}

if (document.readyState === "loading") {
  document.addEventListener("DOMContentLoaded", mount);
} else {
  mount();
}
