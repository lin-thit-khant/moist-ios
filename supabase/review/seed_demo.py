#!/usr/bin/env python3
"""Rawdea demo data: prints SQL that WIPES local content and loads a full, lifelike set.

LOCAL SUPABASE ONLY. Keeps the design-review account (and its password) and deletes
every other account, post, Project and interaction. Back up first:

  docker exec supabase_db_Moist pg_dump -U postgres -d postgres -Fc > backup.dump
  python3 supabase/review/seed_demo.py | docker exec -i supabase_db_Moist \
      psql -U postgres -v ON_ERROR_STOP=1 -q -v confirm_wipe=yes

All people are fictional. Only the design-review account can sign in.
"""

import random

random.seed(20261130)
out = []
emit = out.append


def q(text):
    return "'" + text.replace("'", "''") + "'"


def uid(n):
    if n == 0:
        return "pg_temp.me()"
    return f"'0000dddd-a{n:03d}-4000-8000-000000000000'::uuid"


def pid(n):
    return f"'0000dddd-0001-4000-8000-{n:012d}'::uuid"


def post_id(n):
    return f"'0000dddd-0002-4000-8000-{n:012d}'::uuid"


def comment_id(n):
    return f"'0000dddd-0003-4000-8000-{n:012d}'::uuid"


def ago(hours):
    return f"now() - interval '{int(hours * 60)} minutes'"


# n: (username, display name, bio). 0 is the design-review account.
PEOPLE = {
    1: ("nora_patel", "Nora Patel", "Designer learning to build what I draw."),
    2: ("theo_okafor", "Theo Okafor", "Librarian by day. Notes on notes."),
    3: ("aye_chan", "Aye Chan", "A very small garden in Yangon, second year."),
    4: ("mateo_rivera", "Mateo Rivera", "PhD student. Cities, heat and shade."),
    5: ("hana_sato", "Hana Sato", "One drawing a day, good or not."),
    6: ("kofi_mensah", "Kofi Mensah", "Building a small cabin with my dad."),
    7: ("ingrid_solberg", "Ingrid Solberg-Haraldsdóttir Lindqvist", "Translator. Long name, short sentences."),
    8: ("sam_lee", "Sam", ""),
    9: ("may_thazin", "မေသဇင်", "ရန်ကုန်မှာ မုန့်ဖုတ်နေတယ်။"),
    10: ("lucas_meyer", "Lucas Meyer", "Bikes, mostly broken ones."),
    11: ("priya_raman", "Priya Raman", "Nurse. Teaching myself the cello."),
    12: ("omar_haddad", "Omar Haddad", "Indie developer shipping tiny apps."),
    13: ("zoe_martin", "Zoë Martin", "Film photographer, home darkroom."),
    14: ("deal_dropper", "Deal Dropper", "Offers every hour."),
    15: ("new_neighbor", "Jun Park", "Just joined."),
}

COMMENTS = [
    "This is the part I always get stuck on too.",
    "Love this. Keep posting the failures.",
    "How long did that take you?",
    "I tried something similar last year and gave up too early.",
    "Could you share a photo next time?",
    "The second version sounds better to me.",
    "Saving this for when I start mine.",
    "What would you do differently?",
    "Small steps, but it's clearly moving.",
    "I disagree a little. I'd test it for one more week first.",
    "That detail about timing is really useful.",
    "ဒီအကြံ တော်တော်ကောင်းတယ်။",
    "Following to see how it ends.",
    "You explained that better than the manual.",
    "Same here. Mondays are the hard day.",
    "Worth writing a longer note about this.",
]

N, Q, P, D = "note", "question", "progress", "decision"

# (number, owner, name, description, followers, contributors, steps)
# steps: (kind, text) | (kind, text, [answers], best index or None)
#        | ("move", stage, note) | ("auto", stage) | ("cycle", name, note)
PROJECTS = [
    (101, 0, "Kiln Log", "Glaze tests, failures included. One potter, one kiln, a lot of tiles.", [1, 3, 4, 5, 7], [5], [
        (N, "A glaze log where failed tiles are as visible as the good ones."),
        (N, "Sketching a shelf layout so tiles fire in rows of six."),
        ("move", "in_progress", "The first real firing is booked for Saturday. No more sketching."),
        (P, "First full firing logged. Twelve tiles, five keepers, and a page of notes about the other seven."),
        (D, "Dropping the matte white glaze. It crawls on every tile."),
        (Q, "Should I switch to the cheaper clay body for the next batch, or keep testing this one?", [
            (1, "Keep this one for one more firing. You only just matched the crackle."),
            (3, "Fire two test tiles of each side by side first. Shrinkage is what will catch you."),
            (4, "What does the cheaper one cost per kilo? It might not matter at your volume."),
            (8, "Switch. You can always switch back.")], None),
        (P, "Third firing of the celadon test tiles. Cone 10, slow cool. The crackle finally matches the first batch."),
    ]),
    (102, 0, "Pocket field guide", "A tree guide small enough for a back pocket.", [2, 3, 5], [], [
        (N, "A field guide small enough for a back pocket, one tree per page."),
        (Q, "Drawings or photos for the leaf pages? Photos are faster, drawings explain more.", [
            (5, "Drawings. You can leave out everything that isn't the point."),
            (13, "Photos for the bark, drawings for the leaves.")], 0),
        (N, "Page size test: A7 is too small for a labelled leaf. Trying A6."),
        (P, "Nine pages drafted. The fig page took longer than the other eight together."),
    ]),
    (103, 0, "Morning pages app", "A tiny app that opens straight to a blank page.", [1, 12, 10, 2], [], [
        (N, "One screen, one text box, no folders. That is the whole idea."),
        ("move", "in_progress", "Started building. The blank page already opens in under a second."),
        (P, "Autosave works, even when the phone dies mid sentence."),
        (D, "No streak counter. I want people to come back because it helps, not because a number will reset."),
        ("move", "shipped", "Version 1 is out to twelve friends."),
        (N, "Three of the twelve wrote every day this week. One said the missing menu felt rude at first."),
        ("cycle", "Search", "Cycle 2: finding an old page without adding folders."),
        (Q, "Is full text search enough, or do dates matter more when you look back?", [
            (12, "Dates. I never remember the words, only roughly when."),
            (2, "Both, but ship text search first."),
            (11, "Dates for me, I write about shifts.")], 0),
        (P, "Search finds words across 400 pages without a noticeable wait."),
    ]),
    (104, 1, "Learning SwiftUI in public", "Everything I get wrong while learning.", [0, 2, 12], [0], [
        (P, "Day 14. Navigation stacks still confuse me, so I'm drawing them on paper first."),
        ("move", "in_progress", "Moving from tutorials to my own app."),
        (P, "Small win: text scaling works on every screen now. The trick was deleting fixed heights."),
        (N, "Finally understood why my list kept redrawing. Identity matters more than I thought."),
        (Q, "Do you test layouts on the smallest phone first or last?", [
            (0, "First. Everything after that is a relief."),
            (12, "Last, but I regret it every time.")], 0),
        (D, "No third-party packages until the app is on the store."),
    ]),
    (105, 2, "Night Shift Radio", "A weekly show recorded on train platforms.", [0, 4, 7, 8], [], [
        ("move", "in_progress", "Episode one is scheduled."),
        (P, "Episode 12 recorded on the night platform. The trains do half the editing."),
        (D, "Fifteen minutes per episode, no longer. I cut better than I add."),
        (P, "All twenty episodes are out."),
        ("move", "shipped", "That's the season. Thank you for listening in the middle of the night."),
        (N, "Someone wrote that they play it while closing the bakery. Best review I could ask for."),
    ]),
    (106, 3, "Garden journal, year two", "Notes from four square metres of soil.", [0, 6, 9, 11], [], [
        (N, "Basil is doing better than anything I planted on purpose."),
        (P, "Moved the tomatoes to the east bed. Three weeks of notes say they hated the afternoon sun."),
        ("move", "in_progress", "The monsoon beds are planted."),
        (Q, "How often are you turning your compost in the rainy season?", [
            (6, "Once a week, and I add dry leaves each time."),
            (9, "Twice if it smells, otherwise leave it alone.")], None),
        (P, "First okra. Small, slightly curved, completely delicious."),
        (N, "Rain gauge says 94 mm overnight. The paths are a river."),
    ]),
    (107, 4, "Shade in hot cities", "Thesis notes on who gets shade.", [0, 2, 6, 13], [0], [
        (N, "My supervisor asked what the thesis is about in one sentence. I said \"who gets shade\"."),
        ("move", "in_progress", "Fieldwork starts this week."),
        (P, "Measured surface temperature under three street trees and one bus shelter. The shelter was 9 °C hotter than the worst tree."),
        (Q, "Is midday enough, or should I also measure at dusk when people walk home?", [
            (2, "Dusk. Stored heat is the part nobody writes about."),
            (0, "Both on three streets beats midday on twelve."),
            (13, "Whenever the buses are busiest.")], 1),
        (D, "Narrowing to five streets and measuring them properly."),
        (P, "Chapter two has a first complete draft."),
    ]),
    (108, 5, "A drawing a day", "Good or not.", [0, 1, 7, 13], [], [
        (P, "Day 212. Hands again. Still bad at hands."),
        (P, "Day 213. Drew the same cup from above. It looks like a coin."),
        ("move", "in_progress", "Committing to a full year."),
        (Q, "Do you keep the bad ones?", [
            (1, "All of them. They're the only proof the good ones got better."),
            (7, "I keep them and never look."),
            (0, "Yes, dated.")], 0),
        (N, "Ink runs out at the worst possible line."),
    ]),
    (109, 6, "The cabin", "Twelve square metres, mostly weekends.", [0, 3, 10], [], [
        (N, "Dad says the old window frames are good. They are not square. Neither are we."),
        (P, "Footings poured. Level within four millimetres."),
        ("move", "in_progress", "Walls start going up."),
        (D, "Metal roof. Thatch is lovely and I will not maintain it."),
        (Q, "What insulation would you use in a place this humid?", [
            (3, "Anything that can dry out. Leave an air gap."),
            (10, "Wool, if you can get it cheaply.")], None),
        (P, "Three walls up. It casts a shadow now, which feels like a milestone."),
    ]),
    (110, 7, "Untranslatable", "Words that don't cross over.", [0, 2, 5], [], [
        (N, "Translated a poem where the word for dusk also means the time you stop working."),
        (Q, "Footnote or rewrite when a pun is the whole line?", [
            (2, "Footnote. Readers like being let in."),
            (0, "Rewrite, then confess in the afterword.")], 1),
        (N, "Some sentences are short because the language is tired, not because the writer is."),
        ("move", "in_progress", "Collecting these into a small pamphlet."),
        (P, "Twenty-one words so far, with one example sentence each."),
    ]),
    (111, 8, "Sunday soup", "One pot, every week.", [0, 9], [], [
        (N, "Rule: only what is already in the kitchen."),
        (P, "Week 6: pumpkin and the end of a ginger root."),
        (Q, "What saves a soup that tastes flat?", [
            (9, "Acid. A squeeze of lime at the end."),
            (0, "Salt first, then something sour."),
            (11, "Fried shallots on top.")], 0),
    ]),
    (112, 9, "အိမ်မုန့်ဖို", "အိမ်မှာ ပေါင်မုန့်ဖုတ်ခြင်း။", [0, 3, 8], [], [
        (N, "ဒီနေ့ ပထမဆုံး ပေါင်မုန့် ဖုတ်ကြည့်တယ်။ နည်းနည်း မာနေသေးတယ်။"),
        ("move", "in_progress", "တစ်ပတ် နှစ်ခါ ပုံမှန် ဖုတ်ဖြစ်ပြီ။"),
        (Q, "မိုးတွင်းမှာ မုန့်ညက် ဘယ်လောက်ကြာ နှပ်သင့်လဲ။", [
            (3, "ပုံမှန်ထက် မိနစ် ၂၀ လောက် လျှော့ကြည့်ပါ။"),
            (8, "Watch the dough, not the clock.")], 0),
        (P, "ဒီတစ်ခါ အပေါ်ခွံ ကြွပ်ကြွပ်လေး ရပြီ 🍞"),
        ("move", "shipped", "ရပ်ကွက်ထဲ စရောင်းနေပြီ။"),
    ]),
    (113, 10, "Revive the blue bike", "A 1987 frame and optimism.", [0, 6, 12], [], [
        (N, "Seat post is seized. Day one."),
        (P, "Seat post is no longer seized. Day nine."),
        ("move", "in_progress", "All parts are ordered."),
        (D, "Keeping the original paint, scratches and all."),
        (Q, "Friction shifters or modern indexed ones?", [
            (6, "Friction. Fewer things to tune."),
            (12, "Indexed if you ride in traffic.")], None),
        ("auto", "early"),
        (N, "Found a crack near the bottom bracket. Back to the drawing board."),
    ]),
    (114, 11, "Cello at forty", "Twenty minutes between shifts.", [0, 5, 7], [], [
        (P, "Open strings for a whole week. The neighbours have been patient."),
        ("move", "in_progress", "Found a teacher on Thursdays."),
        (Q, "How do you practise when you're tired?", [
            (5, "Five minutes of the easy thing. It usually turns into twenty."),
            (0, "Slow scales. They don't need a brave mood."),
            (7, "I don't. Sleep is practice too.")], 0),
        (P, "First piece with a real melody, mostly in tune."),
    ]),
    (115, 12, "Tiny apps club", "Ship something small every month.", [0, 1, 2, 10], [0], [
        (N, "Rule: if it needs a settings screen, it isn't tiny."),
        ("move", "in_progress", "Month one has begun."),
        (P, "Shipped a unit converter for bakers. Nine users, two are my parents."),
        (D, "No ads in anything. It is a club, not a business."),
        (Q, "What is the smallest feature you shipped that people thanked you for?", [
            (1, "Remembering the last tab."),
            (0, "An undo button."),
            (10, "Dark text on a light background, honestly.")], 1),
        ("move", "shipped", "Month one is done."),
        ("cycle", "Month two", "A timer that only counts up."),
        (P, "The timer counts up. That's the feature."),
    ]),
    (116, 13, "Bathroom darkroom", "Black and white, one tray at a time.", [0, 5], [], [
        (N, "The red bulb makes everything look dramatic, including the toothbrush."),
        ("move", "in_progress", "Chemicals arrived. First prints tonight."),
        (P, "First print with a true black. I stood there holding it for ages."),
        (Q, "Why are my highlights muddy?", [
            (5, "Fresh fixer? Mine goes muddy when it's old."),
            (0, "Check for light leaks around the door.")], None),
        ("auto", "shipped"),
    ]),
    (117, 14, "Daily deals", "Offers.", [], [], [
        (N, "Unbelievable offer today only, ask me how."),
        (N, "Second unbelievable offer, even more unbelievable."),
    ]),
    (118, 1, "Type specimens", "Letters I photograph around town.", [0, 7], [], [
        (N, "A pharmacy sign with three different letter a shapes."),
        (P, "Forty signs catalogued by street."),
        (Q, "Group by decade or by neighbourhood?", [(0, "Neighbourhood. You can walk it.")], 0),
    ]),
    (119, 2, "Reading log 2026", "One line per book.", [0], [], [
        (N, "The best notes I keep are the ones I almost didn't write down."),
        (N, "Finished a book about maps. It was really about who gets left off them."),
        (P, "Thirty books in. Seven worth rereading."),
    ]),
    (120, 3, "Seed swap map", "Who has spare seeds within walking distance.", [0, 6, 9, 15], [], [
        (N, "A map of who has spare seeds within walking distance."),
        (Q, "What should a listing show besides the plant name?", [
            (0, "The month the seeds were saved. Old seed is the usual disappointment."),
            (6, "Whether pickup is outside or by knocking."),
            (9, "A photo of the parent plant.")], 0),
        ("move", "in_progress", "Eleven neighbours have signed up."),
        (P, "First sketch of the map is up. Nineteen kinds of seed."),
    ]),
]

CATEGORIES = {
    101: "craft", 102: "design", 103: "software", 104: "software", 105: "music",
    106: "food_garden", 107: "research", 108: "art", 109: "making", 110: "writing",
    111: "food_garden", 112: "food_garden", 113: "making", 114: "music",
    115: "software", 116: "art", 117: "other", 118: "design", 119: "writing",
    120: "food_garden",
}

# Long and unusual posts so layouts get exercised.
LONG = ("I keep rewriting the same paragraph about why I started. The honest version is that I "
        "wanted one place where the boring middle of making something is allowed to be visible: "
        "the week nothing moved, the test that proved nothing, the evening I nearly gave up and "
        "went to bed instead. Writing those down turned out to be the part that keeps me going. "
        "If you are in your own boring middle, this is me waving from mine.")

emit(r"""\if :{?confirm_wipe}
\else
  \echo 'Refusing to wipe: pass -v confirm_wipe=yes (local Supabase only).'
  \quit
\endif
begin;

create function pg_temp.me() returns uuid language sql stable as $$
    select id from public.profiles where username = 'designreview';
$$;

do $$
begin
    if pg_temp.me() is null then
        raise exception 'The designreview account is missing';
    end if;
end $$;

create function pg_temp.act_as(who uuid) returns void language plpgsql as $$
begin
    perform set_config('request.jwt.claims',
        json_build_object('sub', who, 'role', 'authenticated')::text, true);
end $$;

grant execute on all functions in schema pg_temp to authenticated;

-- Wipe ---------------------------------------------------------------------
truncate public.comment_likes, public.content_reports, public.notification_preferences,
    public.notifications, public.post_bookmarks, public.post_comments, public.post_likes,
    public.posts, public.project_cycles, public.project_follows, public.project_members,
    public.project_stage_credits, public.project_stage_events, public.project_suggestions,
    public.projects, public.user_blocks, public.user_follows,
    private.moderation_enforcements, private.moderation_review_events,
    private.rawdea_held_post_events, private.rawdea_held_posts, private.rawdea_moderators,
    private.rawdea_post_log, private.rawdea_safety_request_events,
    private.rawdea_safety_requests cascade;
delete from auth.users where id <> pg_temp.me();
update auth.users set created_at = now() - interval '220 days' where id = pg_temp.me();
update public.profiles
set display_name = 'Design Reviewer', bio = 'Testing every corner of Rawdea. Potter on weekends.'
where id = pg_temp.me();
-- So the moderation queue can be reviewed too.
insert into private.rawdea_moderators (user_id) values (pg_temp.me());
""")

# People
for n, (username, name, bio) in PEOPLE.items():
    age = "1 day" if n == 15 else f"{200 - n} days"
    emit(f"""insert into auth.users (id, instance_id, aud, role, email, email_confirmed_at,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at)
values ({uid(n)}, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
    '{username}@demo.rawdea.test', now(), '{{"provider":"email","providers":["email"]}}', '{{}}',
    now() - interval '{age}', now() - interval '{age}');
update public.profiles set username = {q(username)}, display_name = {q(name)}, bio = {q(bio)}
where id = {uid(n)};""")

# People follows
for follower, followed in (
    [(0, x) for x in (1, 2, 3, 4, 5, 9, 12)]
    + [(x, 0) for x in (1, 2, 3, 4, 5, 7, 8, 12)]
    + [(1, 2), (2, 1), (3, 9), (9, 3), (5, 13), (13, 5), (10, 6), (12, 1)]
):
    emit(f"insert into public.user_follows (follower_id, followed_user_id) values ({uid(follower)}, {uid(followed)});")

next_post = 0
next_comment = 0
all_posts = []  # (sql id, author, kind, hours ago)
all_comments = []  # (sql id, author)


def add_post(author, project, kind, text, hours):
    global next_post
    next_post += 1
    ref = post_id(next_post)
    emit(f"insert into public.posts (id, user_id, project_id, kind, content, created_at) "
         f"values ({ref}, {uid(author)}, {pid(project)}, '{kind}', {q(text)}, {ago(hours)});")
    all_posts.append((ref, author, kind, hours))
    return ref


def add_comment(post, author, text, hours):
    global next_comment
    next_comment += 1
    ref = comment_id(next_comment)
    emit(f"insert into public.post_comments (id, post_id, user_id, content, created_at) "
         f"values ({ref}, {post}, {uid(author)}, {q(text)}, {ago(max(hours, 0.02))});")
    all_comments.append((ref, author))
    return ref


def as_user(who, statement):
    emit(f"select pg_temp.act_as({uid(who)});\nset local role authenticated;\n{statement}\n"
         "reset role;\nselect set_config('request.jwt.claims', '', true);")


def backdate_move(project, hours):
    """Gives the newest change, and any post written for it just now, its date."""
    emit(f"""update public.posts set created_at = {ago(hours)}
where id in (select post_id from public.project_stage_events where project_id = {pid(project)}
             order by created_at desc limit 1) and created_at = now();
update public.project_stage_events set created_at = {ago(hours)}
where project_id = {pid(project)} and created_at = now();
select set_config('rawdea.undo_cycle', 'on', true);
update public.projects set stage_changed_at = {ago(hours)} where id = {pid(project)};
select set_config('rawdea.undo_cycle', '', true);""")


for index, (number, owner, name, description, followers, contributors, steps) in enumerate(PROJECTS):
    # The newest activity differs per Project, so Home mixes them.
    newest = [1, 3, 6, 9, 14, 2, 20, 4, 30, 40, 52, 5, 8, 60, 11, 75, 96, 130, 170, 17][index]
    gaps = [random.uniform(10, 70) for _ in steps]
    times = []
    t = newest
    for gap in reversed(gaps):
        times.append(t)
        t += gap
    times.reverse()
    started = t + 48
    pinned = "true" if number in (101, 104, 109) else "false"
    emit(f"\n-- {name}\ninsert into public.projects (id, user_id, name, description, is_pinned, created_at, stage_changed_at) "
         f"values ({pid(number)}, {uid(owner)}, {q(name)}, {q(description)}, {pinned}, {ago(started)}, {ago(started)});")
    for follower in followers:
        emit(f"insert into public.project_follows (follower_id, project_id, created_at, last_seen_at) "
             f"values ({uid(follower)}, {pid(number)}, {ago(started - 1)}, {ago(random.uniform(20, 200))});")

    # Contributors first earn a place with an approved suggestion.
    for helper in contributors:
        if helper not in followers:
            emit(f"insert into public.project_follows (follower_id, project_id) values ({uid(helper)}, {pid(number)});")
        text = "A suggestion: write down what surprised you, not just what worked."
        as_user(helper, f"select public.rawdea_suggest({pid(number)}, 'note', {q(text)});")
        as_user(owner, f"select public.rawdea_decide_suggestion(id, true) from public.project_suggestions "
                       f"where project_id = {pid(number)} and user_id = {uid(helper)} and status = 'waiting';")
        emit(f"update public.posts set created_at = {ago(started - 3)} where project_id = {pid(number)} "
             f"and user_id = {uid(helper)} and suggestion_id is not null;")
        as_user(owner, f"select public.rawdea_invite_contributor({pid(number)}, {uid(helper)});")
        # Invitations to the design reviewer on 107 and 115 stay open or accepted.
        if not (helper == 0 and number == 107):
            as_user(helper, f"select public.rawdea_respond_to_invite({pid(number)}, true);")
            emit(f"update public.project_members set joined_at = {ago(started - 4)} "
                 f"where project_id = {pid(number)} and user_id = {uid(helper)};")

    for step_index, (step, hours) in enumerate(zip(steps, times)):
        if step[0] == "move":
            _, stage, note = step
            ref = add_post(owner, number, P, note, hours)
            as_user(owner, f"select public.rawdea_set_project_stage({pid(number)}, '{stage}', {ref});")
            backdate_move(number, hours)
            for helper in random.sample([x for x in followers if x != 14], min(len(followers), random.randint(0, 2))):
                add_comment(ref, helper, random.choice(COMMENTS), hours - random.uniform(0.2, 2))
        elif step[0] == "auto":
            as_user(owner, f"select public.rawdea_set_project_stage({pid(number)}, '{step[1]}');")
            backdate_move(number, hours)
        elif step[0] == "cycle":
            _, cycle_name, note = step
            as_user(owner, f"select public.rawdea_start_cycle({pid(number)}, {q(note)}, {q(cycle_name)}, 'in_progress');")
            backdate_move(number, hours)
            emit(f"update public.project_cycles set started_at = {ago(hours)} where project_id = {pid(number)};\n"
                 f"update public.projects set cycle_started_at = {ago(hours)} where id = {pid(number)};")
        else:
            kind, text = step[0], step[1]
            answers = step[2] if len(step) > 2 else None
            ref = add_post(owner, number, kind, text, hours)
            if answers:
                refs = [add_comment(ref, who, answer, hours - (i + 1) * 0.3)
                        for i, (who, answer) in enumerate(answers)]
                if step[3] is not None:
                    emit(f"update public.posts set best_reply_id = {refs[step[3]]} where id = {ref};")
            elif random.random() < 0.65:
                crowd = [x for x in (followers or [0]) if x != 14]
                for i in range(random.randint(1, 4)):
                    add_comment(ref, random.choice(crowd + [owner]), random.choice(COMMENTS), hours - (i + 1) * 0.25)
        # Contributors add their own posts partway through.
        if step_index == 2:
            for helper in contributors:
                if not (helper == 0 and number == 107):
                    ref = add_post(helper, number, random.choice([N, P]),
                                   f"From the sidelines of {name}: I tried one part of this and it held up.", hours - 0.5)
                    add_comment(ref, owner, "Thank you, this is exactly what I couldn't see.", hours - 0.7)

for number, category in CATEGORIES.items():
    emit(f"update public.projects set category = '{category}' where id = {pid(number)};")

# Extra everyday posts until the feed is well past 100.
EXTRA = [
    "Tried it before breakfast. Worked better than expected.", "Nothing moved this week, and that's allowed.",
    "Wrote the plan on one index card. If it doesn't fit, it's two projects.", "Small fix, big relief.",
    "Asked a stranger for advice and got a very good answer.", "Half done, which is more than yesterday.",
    "Threw away version one without any regret.", "The cheap option was fine all along.",
    "Took a photo for the log before touching anything.", "Found my notes from last month. Past me was right.",
]
QUESTIONS = ["What would you try next?", "Is this worth another weekend?", "Which version would you keep?"]
for i in range(56):
    number, owner, name = random.choice([(p[0], p[1], p[2]) for p in PROJECTS if p[1] != 14])
    kind = random.choices([N, P, Q, D], [5, 4, 2, 1])[0]
    text = random.choice(QUESTIONS) if kind == Q else random.choice(EXTRA)
    if kind == D:
        text = "Decided: " + text[0].lower() + text[1:]
    hours = random.uniform(0.3, 24) if i < 14 else random.uniform(24, 320)
    ref = add_post(owner, number, kind, text, hours)
    if random.random() < 0.5:
        for j in range(random.randint(1, 3)):
            add_comment(ref, random.choice([x for x in range(0, 14)]), random.choice(COMMENTS), hours - (j + 1) * 0.05)

# A long post, a long discussion, and posts the viewer has hidden.
long_post = add_post(0, 101, N, LONG[:500], 7)
for i in range(32):
    add_comment(long_post, random.choice([1, 2, 3, 4, 5, 7, 8, 11, 12, 0]), random.choice(COMMENTS), 6.9 - i * 0.2)
add_post(0, 102, N, "A link I keep going back to: https://example.com/leaf-shapes", 28)
hidden = add_post(0, 101, N, "Draft thought I hid from everyone else.", 44)
emit(f"update public.posts set is_hidden = true where id = {hidden};")

# A contributor's post the owner hid from the Project.
emit(f"""select pg_temp.act_as(pg_temp.me());
set local role authenticated;
select public.rawdea_owner_set_post_hidden(id, true) from public.posts
where project_id = {pid(101)} and user_id = {uid(5)} and suggestion_id is null limit 1;
reset role;
select set_config('request.jwt.claims', '', true);""")

# Suggestions waiting, declined and sent by the viewer.
for who, project, kind, text in [
    (1, 101, N, "Photograph each tile against the same grey card."),
    (4, 101, Q, "Have you tried a slower ramp for the first hour?"),
    (3, 102, P, "I drew the tamarind page, if you want it."),
]:
    as_user(who, f"select public.rawdea_suggest({pid(project)}, '{kind}', {q(text)});")
as_user(7, f"select public.rawdea_suggest({pid(101)}, 'note', 'A glossary would help newcomers.');")
as_user(0, f"select public.rawdea_decide_suggestion(id, false) from public.project_suggestions "
           f"where project_id = {pid(101)} and user_id = {uid(7)} and status = 'waiting';")
as_user(0, f"select public.rawdea_suggest({pid(106)}, 'question', 'Would a raised bed help with the flooding?');")
as_user(0, f"select public.rawdea_suggest({pid(114)}, 'note', 'Record yourself once a month and compare.');")
as_user(11, f"select public.rawdea_decide_suggestion(id, true) from public.project_suggestions "
            f"where project_id = {pid(114)} and user_id = pg_temp.me() and status = 'waiting';")

# Boosts, answer boosts and saves.
for ref, author, kind, hours in all_posts:
    crowd = [x for x in range(0, 14) if x != author]
    count = random.choices([0, 1, 2, 3, 5, 8, 12, 13], [18, 18, 18, 16, 14, 9, 5, 2])[0]
    for who in random.sample(crowd, min(count, len(crowd))):
        emit(f"insert into public.post_likes (post_id, user_id) values ({ref}, {uid(who)}) on conflict do nothing;")
emit("""-- Stage posts the database wrote get a few too.
insert into public.post_likes (post_id, user_id)
select e.post_id, f.follower_id
from public.project_stage_events e
join public.project_follows f on f.project_id = e.project_id
where e.auto_post on conflict do nothing;""")
for ref, author in all_comments:
    if random.random() < 0.35:
        for who in random.sample([x for x in range(0, 14) if x != author], random.randint(1, 5)):
            emit(f"insert into public.comment_likes (comment_id, user_id) values ({ref}, {uid(who)}) on conflict do nothing;")
saved = random.sample([p for p in all_posts if p[1] != 14], 28)
for i, (ref, *_rest) in enumerate(saved):
    emit(f"insert into public.post_bookmarks (user_id, post_id, created_at) values (pg_temp.me(), {ref}, {ago(i * 5 + 1)});")
for who in (1, 2, 3, 5):
    for ref, *_rest in random.sample(all_posts, 6):
        emit(f"insert into public.post_bookmarks (user_id, post_id) values ({uid(who)}, {ref}) on conflict do nothing;")

# Moderation: held posts (one waiting, one rejected then appealed), reports, a block.
as_user(15, "select public.rawdea_hold_post('Two good places: https://example.com/a and https://example.org/b');")
as_user(15, "select public.rawdea_hold_post('My shop is at www.example.net if anyone wants to look');")
as_user(0, "select public.rawdea_moderation_decide_held(id, false, false) from public.rawdea_moderation_held_queue() "
           "where content like 'My shop%';")
emit(f"""select pg_temp.act_as({uid(15)});
set local role authenticated;
select public.rawdea_appeal_held_post(id) from public.rawdea_my_held_posts() where content like 'My shop%';
reset role;
select set_config('request.jwt.claims', '', true);""")
as_user(0, "select public.rawdea_hold_post('Reference pages: https://example.com/glaze and https://example.org/cone', "
           f"{pid(101)});")
for reporter, project, reason, explanation in [
    (3, 117, "spam", "The same offer over and over."),
    (8, 117, "other", "Looks like a scam account."),
    (0, 117, "spam", None),
]:
    as_user(reporter, f"select public.rawdea_submit_report('post', (select id from public.posts where project_id = {pid(project)} "
                      f"order by created_at desc limit 1), '{reason}', {q(explanation) if explanation else 'null'});")
as_user(1, f"select public.rawdea_submit_report('account', {uid(14)}, 'spam', null);")
emit(f"insert into public.user_blocks (blocker_id, blocked_id, blocked_username, blocked_display_name) "
     f"values (pg_temp.me(), {uid(14)}, 'deal_dropper', 'Deal Dropper');")

# Activity reads naturally: dated like its source, older rows already read.
emit("""
update public.notifications n set created_at = c.created_at
from public.post_comments c where c.id = n.comment_id;
update public.notifications n set created_at = least(p.created_at + random() * interval '30 hours', now() - interval '2 minutes')
from public.posts p where p.id = n.post_id and n.comment_id is null;
update public.notifications n set created_at = e.created_at
from public.project_stage_events e
where n.post_id is null and e.project_id = n.project_id and e.to_stage = n.stage
  and n.kind in ('stage_change', 'credited');
update public.notifications set created_at = now() - random() * interval '12 days'
where post_id is null and stage is null;
update public.notifications set is_read = created_at < now() - interval '1 day';
commit;
""")

print("\n".join(out))
