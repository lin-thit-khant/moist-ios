# Rawdea

A project-centered iOS social app. Each Project has its own timeline and stages, and you can follow a Project or a person independently.

Built with SwiftUI and Supabase. In development, not yet on the App Store.

## Features

- **Projects:** a timeline for each Project, three stages (Early, In progress, Shipped) and cycles.
- **Posts:** notes, questions, progress updates and decisions, with comments, likes, saves and local drafts.
- **Collaboration:** followers can suggest updates, and owners can invite up to five approved suggesters as contributors.
- **Discovery:** Home and Following feeds, search for people, Projects and posts, and an Activity tab.
- **Accounts:** email sign-up and sign-in, password reset, profile editing and account deletion.
- **Safety:** blocking, reporting, content filtering, held-for-review posts and moderator tools.
- **Appearance and accessibility:** Light and Dark, Dynamic Type and Reduce Motion support. Accessibility testing is still in progress.

## Requirements

- Xcode with an iOS 27 SDK (the test target requires iOS 27; the app targets iOS 17 and later)
- Docker and the [Supabase CLI](https://supabase.com/docs/guides/local-development)

## Run locally

1. Start Supabase:

   ```bash
   supabase start
   ```

   If you already have a local database, apply migrations merged to main with `supabase migration up --local`, from main only (see [Testing](#testing)).

2. Create both config files. The Xcode project expects each to exist.

   ```bash
   cp Local.xcconfig.example.txt Local.xcconfig
   cp Hosted.xcconfig.example.txt Hosted.xcconfig
   ```

3. In `Local.xcconfig`, set `SUPABASE_KEY` to the local publishable key shown by `supabase status`.

4. Open `Rawdea.xcodeproj`, select the `Rawdea` scheme with the `Local` build configuration, and run.

Some folders and identifiers still use the project's earlier name, Moist.

## Project layout

| Path | Contents |
| --- | --- |
| `Moist/` | App source: views, view models, services, models and design system |
| `RawdeaTests/` | XCTest suite |
| `supabase/migrations/` | Database schema and row-level security |
| `supabase/tests/` | SQL tests |
| `.maestro/` | [UI flows](.maestro/README.md) |

## Testing

Run the tests with the `Local` configuration, replacing the simulator name with one you have installed:

```bash
xcodebuild test -project Rawdea.xcodeproj -scheme Rawdea -configuration Local -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
```

Some tests are skipped unless extra environment variables are set. Run automated tests against local Supabase only.

### Shared local database

Every branch and worktree uses the same local database, so a branch must never change its schema (`supabase migration up`, `db reset`, or running a migration through psql or Studio).

- **SQL tests:** run them in a throwaway copy of the database, which also applies the branch's new migrations and is dropped afterwards. It needs the local stack running.

  ```bash
  scripts/db-scratch.sh <worktree-or-branch>
  ```

  The copy includes whatever the shared database already has. A migration already applied there is not run again, even if the branch changed it.

- **New migrations:** apply them to the shared database only after they merge to main, by whoever merged them. If the CLI reports an out-of-order migration, add `--include-all`.
- **XCTest data tests that need a new schema:** wait until the migration is merged, or run a second Supabase stack on other ports (about 1-2 GB more RAM).
- **Leftover test accounts:** this lists accounts XCTest did not clean up. Add `--delete` to remove them.

  ```bash
  scripts/db-sweep-fixtures.sh
  ```
