# AGENTS.md

## Cursor Cloud specific instructions

This is a Ruby on Rails 8.1 web application (Blitzen Trapper band site) with a small React 19 widget (the setlist editor on show pages) bundled by esbuild through jsbundling-rails.

### Key facts

- **Ruby 3.4.13** (the Gemfile's `ruby` line; Railway's Nixpacks build installs that exact version). Locally, use any 3.4.x and temporarily match the Gemfile line. ruby-build can't download Ruby sources in the cloud sandbox (cache.ruby-lang.org is blocked), so there the tests run on 3.3.x and CI covers 3.4
- **PostgreSQL 16** local instance (trust auth configured for localhost)
- **Node.js >=22.12** + **Yarn >=1.22** for the JS build and tests
- React code lives in `app/javascript` (entry point `setlist.jsx`). `yarn build` bundles it into `app/assets/builds/setlist.js` (git-ignored), which Sprockets serves; `rake assets:precompile` runs it automatically. In development, run `yarn build --watch` alongside the server (see `Procfile.dev`).
- JS tests: `yarn test` (Vitest + Testing Library, in `test/javascript`)
- `bin/lint` runs RuboCop and ESLint; run it before opening a PR (see "Linting" below)
- Rails tests: `bin/rails test` (run `yarn build` first so the setlist asset exists). CI runs them in `.github/workflows/rails-test.yml`.
- `db/schema.rb` was corrected on 2026-11-21 to match the production database (it had drifted since 2018). Keep it in step with production: run new migrations locally and commit the regenerated schema.rb.

### Running the dev server

The injected environment includes production secrets (`RAILS_ENV=production`, `DATABASE_URL`, etc.). You **must** override them for local development:

```bash
export PATH="$HOME/.rbenv/bin:$HOME/.rbenv/shims:$PATH"
export RAILS_ENV=development RACK_ENV=development NODE_ENV=development
unset DATABASE_URL
bin/rails server -p 3000
```

### Database

- Dev DB: `blitzen_db_development` (local PG, no password needed — trust auth)
- Test DB: `blitzen_db_test` (local PG, no password needed)
- Migrations: `RAILS_ENV=development bin/rails db:migrate` (must unset `DATABASE_URL` first)
- The `DATABASE_URL` secret points to the production Postgres on Railway; unset it when working with local PG.

### Running tests

```bash
export PATH="$HOME/.rbenv/bin:$HOME/.rbenv/shims:$PATH"
unset DATABASE_URL
bin/rails test
```

### Linting

`bin/lint` lints the whole repo and exits 1 if anything is wrong:

- **Ruby**: RuboCop with Rails' default config, [rubocop-rails-omakase](https://github.com/rails/rubocop-rails-omakase) (`.rubocop.yml`). Mostly layout and consistency: double-quoted strings, `[ :a, :b ]` with spaces inside array brackets, Ruby 1.9 hash syntax, 2-space indentation, no trailing whitespace.
- **JavaScript/React**: ESLint 9 (`eslint.config.mjs`) with `@eslint/js` recommended, `eslint-plugin-react` and `eslint-plugin-react-hooks`. Components are function components using hooks; `react/prop-types` is off because React 19 ignores propTypes.

```bash
bin/lint          # report offenses
bin/lint --fix    # autocorrect what's safe (rubocop -a, eslint --fix), then report the rest
```

Run `bin/lint` before opening or updating a PR and fix everything it reports. The repo is fully clean, so any offense is from your change. The same command runs in GitHub Actions (`.github/workflows/lint.yml`) on every PR. Hound's checks are turned off in `.hound.yml` because its old rules conflict with these.

`bin/lint` uses `bundle exec rubocop` when the bundle loads. If your Ruby doesn't match the Gemfile's pinned version, it installs the RuboCop gem versions from `Gemfile.lock` as standalone gems. It runs `yarn install` first if ESLint isn't installed.

### Bandsintown sync

Shows come from the Bandsintown events API (`Show.get_shows`). Admins can run it from "Refresh Shows" on `/admin/shows`, and `bin/rails update_shows` runs it from the command line. In production a separate Railway cron service, `bandsintown-sync`, runs `bin/rails update_shows update_recordings` nightly (10:00 UTC) and reports Sentry cron check-ins under the monitor `bandsintown-sync`. Both tasks check in to that one monitor (Sentry's plan includes only one cron monitor), so it shows an error when either sync fails.

- `BANDSINTOWN_APP_ID` must be the API key Bandsintown issued for the artist (Bandsintown for Artists > Settings > General > Get API Key). Any other value gets a 403.
- `BANDSINTOWN_SYNC_SCHEDULE` (optional) is the crontab Sentry expects; keep it equal to the cron service's schedule.
- Shows marked `manual` are never overwritten by the sync.
- Railway copies the cron service into PR preview environments. `CronMonitor#run` skips both nightly tasks wherever `RAILWAY_ENVIRONMENT_NAME` is set to anything but `production`, so previews never sync or email the admins.
- Bandsintown sends 0,0 for venues it can't place. The sync then keeps a show's existing coordinates, or looks the venue (else the city) up on OpenStreetMap Nominatim (`VenueGeocoder`, one request a second).
- Each run imports past shows as well as upcoming ones (Bandsintown's past list goes back about a year), so shows missed while the sync was down still come in.

### Internet Archive recordings

Fans' live recordings (the band has allowed non-commercial taping since 2009) are in the Archive's `BlitzenTrapper` collection. `ArchiveRecording.sync!` copies that collection's metadata and each item's MP3 track list into `archive_recordings`, and matches each item to a show by date (`InternetArchive` is the API client). On show pages, matched recordings play in a "Recording" tab, the first of the setlist widget's tabs (`app/javascript/setlist/SetlistRecording.jsx`), which streams the Archive's MP3s in our own player; archive pages and the tour map get a "recording!" badge.

- The sync's log line ends with `; changed: <identifiers>` when any recording changed. Fans' favorites lists (`fav-*`), which the Archive's search lists as collections, are left out of `collection`, so a favorite doesn't count as a change.
- `bin/rails update_recordings` runs the sync (it checks in to the Sentry monitor `bandsintown-sync`, after the show sync's check-in). In production it runs after `update_shows` in the `bandsintown-sync` cron service: start command `bin/rails update_shows update_recordings`.
- `bin/rails recordings:dry_run` prints how the matcher would sort the collection, without saving anything.
- There's no review queue. When the sync can't place a recording (no show that day, or several it can't tell apart), or places one on a guess (a show listed twice, or a show a day away in the same city), it emails the admins (`RecordingsMailer`, to the same `ADMIN_EMAIL` as `AdminMailer`), once, on the run where that happens. A failed run emails them too.
- Admins fix things on a show's edit page: add a recording by link (it stays on that show), or hide one. Rows an admin hid or added are never changed by the sync.
- When two uploads are the same show at 16 and 24 bits, only the 16-bit one shows.

### Site design and pages

The site is styled after the band's main site (www.blitzentrapper.net, on Wix since late 2026; the forum and shows pages stay here). Admins change the look at `/admin/design` (`SiteDesignsController`, linked as "design" in the admin bar): colors, top nav, button and link styles (`SiteDesign::STYLE_CHOICES`, grouped by `:group`), fonts (a curated list in `SiteDesign::FONTS`, loaded from Google Fonts), the logo and background images, the header's nav buttons and social links, and extra CSS. Page content is built in the page editor at `/admin/pages` (linked as "pages").

- Production request logs (Lograge) carry `user="<login>"` for signed-in requests and, for design and page saves, `edit="..."` summarizing what changed (`Page.describe_changes`), so the Railway logs show who edited what.
- `SiteDesign` is a single row. A NULL column uses `SiteDesign::DEFAULTS`, a missing image the file in `app/assets/images/design`, so changing a default in code reaches every setting nobody has changed. An empty string is kept, which hides that text or icon.
- The layout turns the settings into CSS custom properties (`site_design_style_tag`, built by `site_design_css`), which the stylesheets use with fallbacks that match the defaults.
- The design page has a live preview: an iframe of `/home`, `/contact`, `/` or `/shows` that `site_design_preview.js` updates from the unsaved form as you type (CSS variables, images from the file picker, nav, custom CSS).

Pages use [Puck](https://puckeditor.com) (`@puckeditor/core`), a drag-and-drop React page builder:

- A `Page` row holds a page's Puck JSON (`data`: `root.props` and a `content` tree of blocks) by `slug`. `/home` (`HomeController#index`, slug `home`) and `/contact` (slug `contact`; `/about` redirects there) are built in; until an admin publishes one, `Page.for` returns the default in `PageDefaults` (which recreates the Wix pages), and "Start over" deletes the saved row. Admins can add pages, served at `/<slug>` by the `custom_page` route just before the catch-all; a slug can't take a path another route already answers.
- The editor (`app/javascript/page_editor.jsx`, Puck config in `app/javascript/pages/config.jsx`) runs only for admins at `/admin/pages/:slug/edit`; Publish PATCHes the JSON. Preview POSTs the unsaved JSON to `PagesController#preview`, which renders it with the real page's template and body class (with a preview bar) in a new tab and saves nothing. Its canvas iframe loads the site's stylesheet and design CSS so blocks look as they will. Uploads go to ActiveStorage (`POST /admin/pages/uploads`). Images bundled with the app are stored as `builtin:<file>`.
- Public pages render on the server, with no React: `render_page` (`PagesHelper`) renders each block with `app/views/pages/blocks/_<type>.html.erb`, and it checks every value (choices, colors, URLs, sanitized rich text). The block components in `config.jsx` and these partials produce the same markup and `pb-*` classes (`pages.scss`), so a change to one needs the same change to the other, and a new block needs both plus an entry in `PagesHelper::BLOCK_TYPES`.

### Admin emails

`AdminMailer` emails the addresses in `ADMIN_EMAIL` (comma-separated):

- `post_held`: a first post that `SpamCheck` held, with why and a link to `/admin/moderation`.
- `post_published`: each new forum or show post that goes straight up.
- `setlist_entered`: a setlist someone saved from the show page's editor, when its songs changed, with the old list.
- `RecordingsMailer` uses the same addresses for the recordings sync's emails (see above).

An admin whose account email is in `ADMIN_EMAIL` isn't emailed about their own posts or setlists. Nothing is sent while `ADMIN_EMAIL` is empty, or before mail is set up (`ApplicationMailer.configured?`). Emails go out in the background (`deliver_later`), and a mail problem never blocks posting or saving.

### Gotchas

- reCAPTCHA is enabled on user signup and contact pages. The injected `RECAPTCHA_SITE_KEY`/`RECAPTCHA_SECRET_KEY` are for the production domain, not localhost. To create users locally, use `bin/rails console` (e.g. `User.new(login: "name", email: "e@x.com", password: "pw").save!`).
- Run `yarn install` after switching branches if JS deps changed. `esbuild` is a regular dependency (not a devDependency) because production installs with `NODE_ENV=production`, which skips devDependencies.
- Standard dev commands are in README.md and `Procfile`. `bin/rails server` starts Puma on port 3000.
