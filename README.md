# Juniper Yard · Community site

A fictional garden and repair workshop in Alderwick. Read the handbook, join
a discussion, attach a file and try editing the front page as a volunteer.

## Run locally

Use ttrek 2.2.0 or later with the [build tools](https://ttrek.sh/docs/getting-started).
From the project directory run

```sh
ttrek install -y
./main.tcl
```

Open [localhost:8080](http://localhost:8080). Use Ctrl-C to stop the server.
`./main.tcl --port 8090` chooses another local port. The named command
`ttrek run -script start` runs the same entry point. For an installed copy
use `ttrek run -package example-community -script start`.

Choose **Join the yard** and register with a test address, first and last
names and a password of at least 15 characters. Enter the six-digit code
displayed locally. You can also sign in by email code. Local codes are for a
private loopback preview. The example creates no accounts on startup.

## Give members a role

Copy just the settings you want to change into a private `site.ini`. For
example, give one verified account administrative access, appoint an editor
and a moderator, and hold new posts for review.

```ini
[groups]
admin = nell@example.test
editor = mira@example.test
moderator = rowan@example.test

[mount@forum]
moderation = true
posting_captcha = false
```

Restart with `./main.tcl --config site.ini`. The host merges overrides with
[etc/config.ini](etc/config.ini) and synchronizes the configured groups.
Use comma-separated addresses for multiple people. The grants are in
[main.tcl](main.tcl). Editors can publish handbook pages and journal entries.
Moderators can review, hide, restore and lock discussions. Administrators
also manage users and groups in `/admin` and edit interface translations.
The admin group itself is managed through configuration.

## Where to make changes

| File | What it controls |
| --- | --- |
| [app.json](app.json) | Named mounts, prefixes, public settings, home route and browser files |
| [site.tcl](site.tcl) | Trusted storage bindings, attachment read checks, author profiles and content import |
| [library/home.tcl](library/home.tcl) | Request-specific widgets, account menu and language selection |
| [templates/layout-yard.jinja](templates/layout-yard.jinja) | Header, footer and shared page assets |
| [public/style.css](public/style.css) | Typography, colour and responsive layout |
| [i18n/yard.json](i18n/yard.json) | English and Canadian French site labels |

The home introduction and schedule come from `content/wiki/home.md` and
`content/wiki/weekly-round.md`. Browser edits appear immediately and survive
restarts with unchanged sources. Changing a source publishes a new revision.
Removing a source deactivates the imported item. Browser-created items live
in the database. Journal filenames use `YYYY-MM-DD-slug.md`.

Mount each file library before its parent. The handbook, journal and forum
use independent scopes at `/wiki/files/`, `/blog/files/` and `/forum/files/`.
The library keeps unattached files private. Readers can open attachments
through published content and visible discussions. Check the effect of
moderation with a second browser window signed out.

## Keep your local data

Use a fresh data directory. The default `data/example-community/` is relative
to the working directory. Keep `accounts.keys`, the SQLite database and
`s3_files/` together. The latter holds local uploads on disk. Stop the
server before copying the directory. Keep backups private.

Run this example on loopback with SQLite. Verification codes appear in the
browser, so use test addresses and keep the preview private.

## Test

Run `make test` with Python 3. It stages a temporary installation, creates
four test accounts and exercises the running server, including moderation,
CSRF, file access, password recovery, grant revocation and restart persistence.
