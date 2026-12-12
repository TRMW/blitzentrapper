// The setlist header as tabs, used when the show has a recording or
// setlist.fm has a setlist for it. Each tab is
// { key, label, action?, onAction?, onSelect? }:
// `action` is a link inside the label, like "edit" in "Setlist (edit)".
export default function SetlistTabs({ tabs, active, onSelect }) {
  return (
    <div className="setlist__tabs" role="tablist">
      {tabs.map((tab) => (
        <div
          key={tab.key}
          role="tab"
          tabIndex={0}
          aria-selected={tab.key === active}
          className={[
            "setlist__tab",
            tab.key === active && "setlist__tab--active",
          ].filter(Boolean).join(" ")}
          onClick={() => (tab.onSelect ? tab.onSelect() : onSelect(tab.key))}
          onKeyDown={(event) => {
            if (event.key === "Enter" || event.key === " ") {
              event.preventDefault();
              tab.onSelect ? tab.onSelect() : onSelect(tab.key);
            }
          }}
        >
          <span className="setlist__tab__label">
            {tab.label}
            {tab.action && (
              <>
                {" ("}
                <a
                  className="setlist__tab__action"
                  onClick={(event) => {
                    event.stopPropagation();
                    tab.onAction();
                  }}
                >
                  {tab.action}
                </a>
                {")"}
              </>
            )}
          </span>
        </div>
      ))}
    </div>
  );
}
