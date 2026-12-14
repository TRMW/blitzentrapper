// Custom Puck fields for the page editor: a color picker that can be left
// blank, and an image field that uploads to the server or takes a link.
import { useState } from "react";
import { FieldLabel } from "@puckeditor/core";
import { hexColor, imageSrc } from "./options";

export function colorField(label) {
  return {
    type: "custom",
    label,
    render: ({ name, value, onChange, field, readOnly }) => (
      <FieldLabel label={field.label || name} readOnly={readOnly}>
        <div className="page-editor-color">
          <input type="color" value={hexColor(value) || "#ffffff"} disabled={readOnly}
                 onChange={(event) => onChange(event.target.value)} aria-label={field.label} />
          <input type="text" value={value || ""} placeholder="None" disabled={readOnly}
                 onChange={(event) => onChange(event.target.value.trim())} />
          {value ? <button type="button" onClick={() => onChange("")}>Clear</button> : null}
        </div>
      </FieldLabel>
    )
  };
}

function csrfToken() {
  return document.querySelector('meta[name="csrf-token"]')?.content;
}

function ImageInput({ value, onChange, label, readOnly, uploadUrl, builtinImages }) {
  const [status, setStatus] = useState(null);

  async function upload(file) {
    if (!file) return;
    setStatus("Uploading…");
    const body = new FormData();
    body.append("file", file);
    try {
      const response = await fetch(uploadUrl, {
        method: "POST", body, headers: { "X-CSRF-Token": csrfToken(), Accept: "application/json" }, credentials: "same-origin"
      });
      const json = await response.json();
      if (!response.ok) throw new Error(json.error || "Upload failed");
      onChange(json.url);
      setStatus(null);
    } catch (error) {
      setStatus(error.message);
    }
  }

  return (
    <FieldLabel label={label} readOnly={readOnly}>
      <div className="page-editor-image">
        {imageSrc(value, builtinImages) ? <img src={imageSrc(value, builtinImages)} alt="" className="page-editor-image__thumb" /> : null}
        <input type="file" accept="image/png,image/jpeg,image/gif,image/webp" disabled={readOnly}
               onChange={(event) => upload(event.target.files[0])} />
        <input type="text" value={value || ""} placeholder="or paste an image link" disabled={readOnly}
               onChange={(event) => onChange(event.target.value.trim())} />
        {value ? <button type="button" onClick={() => onChange("")}>Remove image</button> : null}
        {status ? <div className="page-editor-image__status">{status}</div> : null}
      </div>
    </FieldLabel>
  );
}

export function imageField(label, uploadUrl, builtinImages) {
  return {
    type: "custom",
    label,
    render: ({ name, value, onChange, field, readOnly }) => (
      <ImageInput value={value} onChange={onChange} label={field.label || name} readOnly={readOnly}
                  uploadUrl={uploadUrl} builtinImages={builtinImages} />
    )
  };
}
