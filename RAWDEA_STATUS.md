# Rawdea status

Last updated: 2026-12-01. Verify with git before starting work. Keep this file under 60 lines.
## Repository
- Branch: main (merged feature branches deleted 2026-11-30). Graphify ignored 57e4c03; tool rules: AGENTS.md, Tools.
- Lin approved pushing after every batch (2026-11-26). No force-push. Never commit .cursor/. Latest confirmed pushed code: 9cfa77c. Earlier code 39d8f8b (Maestro runner). Local review data: seed_project_lab.sql.
## Done (verification gaps are under Unverified)
- Milestones 1-14. UI/UX batches 1-10 48884a4 to 72f9b3f; Direction C 0-7 4674049 to 61c0559. Accessibility 421046a, icon 68ea27b, loader 5580fdd, pull to refresh 4ba8677, Home reader c5a645f, auth 607dbd3.
- Project Lab data 0b95f6c (hosted database not migrated; older builds cannot unfollow Projects; local Supabase tests need TEST_RUNNER_RAWDEA_LOCAL_SERVICE_KEY, else skip), UI fbc14b9, Following switch 2a04467, part 2 debee19.
- Prototype 1:1 8f2e19b and 1b4594b; gaps closed 4277017. Like animation b0f184a. Stage motion e1980d5, 4d7192b, c7f1229, 5a50611 (Shipped checked: 1/8/50 posts, interruption, Reduce Motion).
- Audit fixes 2baadee (follow-once migration local only; Followers list; usernames). Guideline 1.2 option A f599bd7: moderator entry in Settings, terms tick at sign-up, release check (TEST_RUNNER_RAWDEA_RELEASE_CHECK=1; fails until set).
- Local post drafts e0076b5. Hold for review 628c68e (migration local only; SQL test in supabase/tests passed; 73 XCTest passed, 1 skipped; sampled sizes and Light/Dark).
- Hold follow-up 88c8224, a2aeaab, 54e7154 (migration 20261128130000): stale or suspended-author decisions refused, resends deduplicated, inbox keeps newest load. SQL: second decision refused; 76 XCTest, 1 skipped. Maestro (pre-fix): submit, approve.
- Collaborators e0aba66, 52bba1c, c912d60, e2e25eb, merge e0b43c7, 5d2bb09: followers suggest updates; owner invites approved suggesters (up to 5); stage credit; cycles. 97 XCTest passed, 1 skipped; SQL collaborators and hold_for_review passed.
  Apply migrations 20261128130000 to 170000 with the app (local: `supabase migration up --local`; hosted untouched).
- Home Shipped rows 2995e5d: joined line; 97 XCTest, 1 skipped; Light/Dark, default/largest, Contrast (default size).
- Device testing b5206c7: Info-Local.plist (keep in sync with Info.plist); LAN IP in Local.xcconfig, see its example. Native glass tab bar 780b945 replaces the floating pill; XCTest passed; iPhone 17 simulator checked.
- Profile photos 621100d, review fixes 9cfa77c (migration 20261201090000 local only): 120 XCTest passed, 1 skipped; SQL avatars passed; choose, save, remove, camera refusal checked on iPhone 17. Other worktrees hold copies: rebase on this; the account-deletion branch's SafetyService.swift wins.
- Project page d4f6163 (four rows above the fold, Follow in the toolbar, one Filter menu): 145 XCTest, 0 failures, 20 skipped; owner, follower, filter, People, Shipped and Hidden headers checked on iPhone 17.
## Standing decisions
- 1:1 with prototype Gkq2TXsyMs7N37rMVunFHx (2026-11-27): show counts; system font; darker grey; keep the Following
  switch; no Apple sign-in, Share links or Terms link until real.
- Project timeline posts have no visible buttons (option A); actions on long-press.
- Content loading: RawdeaLoadingIndicator (logo cell); buttons keep the native spinner. No skeletons or shimmer. No repost. No AI attribution. Google sign-in parked (2026-11-27). No Welcome sign-in stubs or growing dot. 2026-11-30: system tab bar. Check UI in light at default text only (no Dark or largest text); send Lin no screenshots. 2026-12-01: owners see the stage badge plus Hidden or Archived.
- Hold for review (2026-11-28), posts only: blocked, then new-account limit (3 an hour, under 7 days), then held (insult pattern, 2+ links, new-account link). Held edits are refused.
## Next (implementation needs Lin's approval)
- Collaborators is parked for a Circles-only test branch: tap through it before any release; no further building.
- Lin: VoiceOver playback, Reduce Motion and Like haptic on a device. Then App Store prep.
- Release blockers (Lin sets them last): contact email, support, privacy and Terms URLs empty; hosted moderator row
  needs an admin; hosted needs migrations 20261128120000 to 170000 (old builds show raw errors) and 20261201090000 with the photo build. Profile photos have no moderation takedown. Terms tick is app-only, not recorded on the server.
## Unverified (device and VoiceOver: unchecked everywhere)
- Device testing: signed build and LAN sign-in from the Mac only; not run on an iPhone. XCTest not run for b5206c7. Tab bar: VoiceOver, real device, below iOS 26. Unread badge is system red (accent override did not apply).
- Collaborators: no hand tap-through or VoiceOver; screens not re-captured after merge; Following tab, Project picker uncaptured.
- Prototype parity: largest text in light, Following stage rows. 1:1 part 1: People and About tabs, description
  editing, long-press post actions.
- Project Lab: empty/error states, stage menu failure alert, question in Dark or large text and as reader, new counts clearing, Share sheet.
- Home reader: Contrast, Motion, empty/error, own/hidden posts. Pull to refresh: other 9 screens, iOS 17. Cell loader:
  other screens, Load More, Contrast.
- Auth: Contrast, iOS 17, small phone, sign-up submit, error/loading states, Reset password; some default-dark and
  scrolled shots predate final tweaks.
- Like: haptic, failure, light largest, other rows. No dark/tinted icon. All-pinned Project. Move, appeals text.
- Guideline 1.2: VoiceOver, account creation, report actions, inbox replies, Resolved list, failed moderator check,
  tick reset on mode switch, live Terms link. No waiting-count badges.
- Hold for review: VoiceOver, Contrast, error/loading states, simultaneous decisions, resend after a real network loss. Few insult patterns; no held-post cap.
- Stage motion: haptics, Contrast, large counts, dark/largest sweep and dots, Reduce Motion list change and dots,
  backgrounded snake. Shipped: haptics, page Contrast, from Early, leaving Shipped, change from Compose. Home Shipped
  row: Reduce Motion, iOS 26.
- Profile photos: taking a photo, loading spinner, refused deletion, device, VoiceOver, upload failures; photos on comments, follow lists, search, contributors, Activity.
- Project page: Follow/Unfollow tap, Archived badge, cycle start/undo, shipped credit, stale-header fix, large text, iOS 17-18; most screens not re-checked after the final rebases.
## Open observations
- Followers cannot unfollow a hidden or archived Project: RLS hides it from non-owners.
- Moderation: report detail and inbox keep the old grey style; guidelines link under 44 pt. Held heading stays pinned at largest text.
- Local/Hosted.xcconfig are bundled as app resources; remove before App Store prep. Burmese in simulator languages loosens line spacing. Home makes one request per followed Project.
- Early dots replay returning to a Home-opened Project (ProjectRouteView rebuilds); haptics uncapped; white current
  stage faint in light; 50-dot snake never settles.
- Home and Timeline can say Answered when the best answerer is blocked. Explore: newest 100.
- Largest text: Like heart touches count; detail count grey (feed crimson). One Dark switch did not update. iOS 27
  confirmations are popovers. Publish returns Home. Home Project target under 44 pt; author target 36 pt and
  overlaps text; tints repeat (critique P1 not approved). Post text labels long.
