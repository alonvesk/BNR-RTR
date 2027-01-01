# Blades and Roses Ready to Raid (BNR RTR) - Changelog

## 1.2.5
- **New: the tab "Big Raids"** beside "Raid Calendar" (two tabs on the window's top edge), for 40-player raids, Onyxia's Lair first: week by week who was
  there when the boss died, who won what, and everyone's score -1 / +0 / +1 (before, this week, next week). Find a name, "Everyone" or
  only "Me", "Show all", loot history, raid rules and a changelog that shows every correction.
- Big Raids, GM and officers: the addon of the raid leader and of the officers in the raid notes who is there at the kill and what dropped. Go over it,
  say what each item was won for (Mainspec, Offspec, nobody else wanted it), then load it: it goes to the whole guild. A week can be
  corrected or removed, or copied and pasted as text.
- Big Raids is off at first: only the guild master sees the tab, and turns it on for the guild with a button in it. The scores follow the rules of Blades N Roses.
- The main window has the guild's logo on its title bar (drawn by GM Leonheart) instead of the round badge and the title text.
- Sign-up list: who is "Signed up" is now listed in the order they signed up, the first at the top. New gear, another spec or a note
  doesn't change the place; cancelling and signing up again does. The other states stay sorted by role and GS. (Players still on an
  older version: the earliest time your addon knows.)
- Fixed: whoever went into a dungeon or a fight while catching up was reported to the officers as "parts lost". Now nothing is
  reported; the addon asks again once they are out.

## 1.2.4
- Fixed: "came" in the raid history counted the leader's raid group wherever it was. With two raids planned at the same time, the
  group of one was noted for the other too, and the people of the other team as "Didn't come". Only the time in the raid's own dungeon
  counts now; a raid the team never entered says "not tracked". Raids already in the history stay as they are.
- Fixed: a raid that went on into the weekly reset had "0" bosses in the history, or none at all. The bosses killed before the
  reset are now kept (the raid leader needs this version).
- After the weekly reset, a raid from before it ends by itself 10 minutes after the team has left the dungeon, instead of 6 hours
  after its start. While the team is still inside, it goes on.
- Fixed: what dropped after the weekly reset, with the team still in the raid, was missing from that raid's loot.

## 1.2.3
- Fixed: "Boss list" of an ended raid whose result nobody noted showed the leader's lockout of now, also after the team had
  raided on (day 1 with the bosses of day 3). It now says that the result isn't known.
- Fixed: master loot showed the same items again and again ("Receiver not known"), once for every player who looked into the
  boss's corpse. Each item now has one row; lists that are already wrong are put right after updating.
- Loot: only the GM and officers see who got an item.

## 1.2.2
- **Loot in the "Boss list" tab**: a boss that dropped something gets a button "Loot (3)". It opens a small window next to
  the raid page with each item, who got it (and the roll), and, if it was traded, who has it now. Purple and orange
  items are shown, blue ones folded. Loot of ordinary monsters is under "Trash" at the end. It fills itself in: from the game's roll
  list, the master looter's corpse, the chat and completed trades (up to 4 hours after the drop). Two of the same item
  from one boss are two rows. It is kept with the leader's raid until the weekly reset.
- **Raid history: who joined later and who left earlier**, with the time ("Came, left 21:05"), so you see who came for
  whom. Joined more than 10 minutes after the group was formed, or left more than 10 minutes before it broke up. The
  raid leader's addon notes it (it needs this version); raids from before have only the minutes.
- Fixed: a message the game refused during a boss fight kept everything after it waiting until you left the raid, so the
  guild didn't hear of the next bosses. It now goes out soon after the fight.
- "Boss list": a boss killed with the raid's leader next to you counts for the team at once, without waiting for the
  leader's addon.
- Catching up after a raid night goes on as long as it brings something new (it used to stop after 4 answers and report
  "still different", though nothing was wrong), and stops when only old data comes.
- Fixed: a raid cancelled days ago was sent again and again to everyone who logged in, by members who had missed the
  cancelling: the main reason for "still different". They now learn that it is cancelled.
- When the game says "The number of messages that can be sent is limited", BNR RTR waits a few seconds.
- Fixed: the small raid list after logging in could stay open when a fight began.

## 1.2.1
- **New tab "Boss list" on the raid page**: the raid's bosses, which ones the team has killed this week (its leader's
  lockout) and which ones you have, each with its portrait and check / cross / ! marks, and one line on top: green = your lockout matches; yellow = the team killed
  bosses you haven't (joining, you lose them); red = you killed bosses the team hasn't (you may not get in). It only
  warns, you can always sign up. "Continue" keeps the progress, also with another leader. When nobody online knows
  the leader's lockout the tab says so. An ended raid keeps its result, also when its leader has an older version (as
  long as someone of the team has this one). Hidden bosses (Umbrinoth) are listed dimmed: no lockout has them.
- **Raid history shows the bosses killed** ("Boss 12/13"), kept for 60 days with the raid; in a raid, hover it for the
  names. Raids from before this version have none.
- Raid history: clicking a name no longer switches came / didn't come (a click by mistake changed it for the whole
  guild). "Removed at the weekly reset" is shown inside the raid, not in the list.
- **Cancelling a "Continue" day brings the day before it back** to the Ended tab (it used to leave the raid list with
  it). It stays ended and can be continued again.
- **Expected length** of a raid (optional, 1 to 6 hours) when making or editing it: Raid info then shows "ends about
  23:30" in everyone's own time. For information only, the raid doesn't end because of it.
- Raid info: "Sign-ups" and "Team" have a row each, so the last number is no longer cut off.
- Fixed: switching the language with the "New raid" page open left some of its lines in the old language.
- Fixed: raid names and notes written in Vietnamese showed boxes instead of letters on English screens.
- Fixed: in the raid history, a member of the team who didn't come showed as "Unknown" to everyone but the leader, and
  the raid as "Nobody tracked this raid's group". Raids already in the history are put right too.
- Fixed: logging in inside a dungeon or during a fight was reported to the officers as trouble catching up ("not
  sent"), and then the slow old way was used. Now the addon waits and catches up as soon as you are out.

## 1.2.0
- **Catching up after logging in is much lighter.** You get only what you missed, compressed: a few messages
  instead of often more than a hundred. It works between members on this version; with older versions it goes the
  old way, so nobody is left out. `/rtr net` shows which way the last one went, `/rtr newsync off` turns it off.
- **Trouble catching up is reported by itself**: when someone's addon loses messages on the way, the GM and officers
  see a small ! next to "Up to date" (hover it for who and when; `/rtr net` lists the last 7 days). `/rtr netalert on`
  adds one chat line per login. Members see nothing, and nothing is sent when all goes well.
- Fixed: sign-ups that arrived in the first seconds after logging in could be missing until the next login.
- Fixed: a member with an empty copy could miss some sign-ups when one player had to send them many big raids.
- New command `/rtr synctest`: checks whether the new, compressed way to send raids works on your computer.

## 1.1.12
- **The raid page has two tabs** under a framed header: the raid card's picture behind it, the raid's name, and
  your state on the right ("Signed up", "In team", "Bench", "Waiting to confirm").
  **Raid info** - a box with the raid, its leader, the date (and the day picker for a raid over several days),
  the minimum GS, how many signed up and how many are in the team (per role), then your state with its button
  (Sign up / Cancel sign-up). Under it the leader's note in its own box with a scroll bar: links in it (e.g.
  Discord) are blue, a click opens a small box with the link selected, Ctrl+C to copy. Under the note, the
  leader's letter when there is one (the question with Yes / No, bench, not taken).
  **Sign-up list** - on one row the "Your sign-up" bar (your state in its colour once you are signed up, and
  your spec icons) and the list's bar. Click "Your sign-up" and a small sign-up form drops over the list (your
  state at the top right, with a small letter to click when the leader asks you; Mainspec / Offspec, your gear,
  note, Sign up or Save, Cancel sign-up, Close), then folds up again. The list has more room and a Note column
  (a paper icon: point at it to read the note).
  The window opens on Raid info; picking another raid keeps the tab you are on. The Team / Cancel / End raid /
  Continue buttons show on both tabs.
- **An ended raid is view-only, for everyone** (GM, officers and leaders too): no sign-up, cancel, spec or note
  change, no team moves, bench, take-off or role change. A lock takes the pencil's place next to the raid's name;
  the "Your sign-up" bar turns grey and doesn't open. The Team window still opens, to look at the teams. Only
  **Continue** is left (GM, officers, the raid's leader). Who came is still fixed in History, as before.
- Sign-ups and team moves made after a raid ended (by someone on 1.1.11 or older) are ignored; a change made
  before the end that arrives late still counts.
- **The sign-up list keeps each player's highest GS since they signed up**: putting on tank gear for a dungeon
  or a fishing pole no longer lowers it; better gear still raises it. It starts over when they cancel and sign up
  again, or change their role / spec. The name's tooltip shows "Wearing now: GS 750" when the gear worn now
  scores lower. Also for sign-ups sent by 1.1.11 or older.
- **An open raid letter closes by itself** when its question is gone: you cancelled your sign-up, the leader
  took the question back, the raid was cancelled or has started. No answer is sent; the next letter (if any)
  comes.
- New raid / Continue: the note box is twice as tall (two lines, the text wraps).
- The sign-up list's tooltips and warning sign no longer mention "another raid at the same time" (too busy).
  Signing up yourself still asks first when you have another raid at that time.

## 1.1.11

- A question ("Cancel this raid?", "Don't take ...?", "Delete from the history?"...) is checked again when
  "Yes" is pressed: if the raid was cancelled or changed meanwhile, or you can no longer do it, nothing is done
  (a line in the chat says so). An open question whose raid went away closes by itself.
- **Three tabs above the raid list: Upcoming / Ongoing / Ended** (in place of the "Upcoming raids" bar; the
  "Started - kept until the weekly reset" bar is gone). Each shows how many raids it holds. The window opens on
  Ongoing when you are in a raid running now, else on Upcoming; a raid opened from a letter or the login list
  opens its own tab. A red "!" on a tab: a raid in it waits for your answer.
- **A raid has three states**: upcoming, ongoing (started), ended. **"End raid"** replaces "Cancel raid" while
  it runs (leader, officers, GM): "Played" moves it to Ended (kept until the weekly reset, Continue still there)
  and writes the history at once; "Not played" (only in the first 4 hours: after that it ends as played) puts it
  in History as cancelled. Both ask twice. A raid ends by itself 6 hours after the start (as played), and when it
  is continued on another day. Nothing reopens it.
- **"Cancel raid" asks twice** ("Sure? ... This can't be undone.").
- **History**: played raids in a green frame, cancelled ones in red. A cancelled raid shows only "Cancelled by X"
  (no member list). A raid already in the history as played stays played, even when someone with an older version
  cancels it afterwards.
- Lighter saved data and less traffic: a cancelled raid keeps only what it was and who cancelled it (no sign-ups
  or teams: most of the saved file); only the GM, officers and raid leaders ask for everyone's lockouts after
  logging in (members still send theirs when asked, and no longer keep everyone else's).
- **Raid cards: the raid's picture is now the card's background**, in the raid's colour (Barrow Deeps snow blue,
  Hyjal green, Onyxia purple-red) with its first boss faded in on the right; no small picture any more: more room
  for the raid's name and day. Also in the raid list after logging in. The leader's name is in bold; the crown
  (you lead it) and the person (you signed up) sit right in the top / bottom right corners, outlined in black.
- The raid page's header, the raid letters and the raid picker of "New raid" show the head of the raid's first
  boss. The History list shows the raid's name only (no picture).
- While the History or a new raid is open, no tab is lit; a click on a tab goes back to the raid last open in it
  (the back arrow still goes back page by page).
- Who came: the leader's addon now watches the raid group for 6 hours after the start (was 4), and the raid goes
  into History at 6 hours (when its card moves to Ended), or at once with "End raid".
- A day continued with "Continue" goes into History at once (as played), like "End raid", without waiting 6 hours.
- Fix: an officer pressing "Continue" on someone else's raid could not save it ("The leader must have BNR RTR
  installed", Save greyed out) when that leader was offline or not heard from for 60 days. The raid's own leader
  is always fine now.
- The raid list after logging in ("Upcoming raids (N)") shows only raids that haven't started yet, and N counts
  them (running and ended raids were listed first).
- Ended raids show only the day and time they started (no "started ... ago"), on the card and on the raid page.

## 1.1.10
- **Loading state in the title bar**, left of the version: "Loading data" (turning yellow arrows) while the guild
  sends you what you missed after logging in, then "Up to date" (green tick). Its tooltip: when, how many raids
  changed. A click loads again (at most every 30 seconds). Raid letters wait for the loading to end, so a letter
  from this computer's old copy (already answered on another computer) isn't shown.
- **Raid cards are shorter**: name / day and countdown / leader and team count ("17/20"). How many signed up and
  who made the raid ("Made by ...") are in the card's tooltip. The countdown ("in 1d 6h") is green: easier to read.
- **Your own line in the sign-up list stands out** (soft gold band, gold bar on the left): easy to find yourself.
- **GM / officers can delete a raid from the history**: right-click it, "Delete from the history" (asked first).
  It goes for the whole guild (one short message) and doesn't come back when an older version or someone who was
  offline sends it again; it no longer counts in "came to X of Y raids". Players on 1.1.9 or older still see it
  until they update.
- **"Continue" by an officer who isn't the raid's leader asks first**: "Let the leader of this raid, X, do it.",
  with "Continue anyway" / "Cancel". The leader goes straight on. (Two people pressing Continue on the same raid
  made two identical raids.)
- **"Several teams" is put away for now** (like "Several days"): a new raid has no "Teams" choice, one team, one
  leader. A raid that already has several teams still shows and edits as before.
- **Smaller saved file, faster login**: about half the size. Talent lists are saved as short text (they were most
  of the file), and what we keep of other players goes once it's old: gear and talents after 30 days, the
  "has BNR RTR" mark after 60 days. The gear window asks for them again when opened. Your own characters' talents
  are always kept.
- Fix: after "Continue" on a raid that started less than 6 hours before, the new day didn't show in Upcoming
  raids (the card kept showing the day just played, under "Started"), so a second leader could press Continue
  again. A day continued after it started now counts as over, and the new day is shown at once. Two "continues"
  of the same day are both shown.
- Fix: long Vietnamese notes were cut short for everyone else (the raid note after ~35-50 letters, the sign-up
  note after ~25), sometimes with a broken last letter. A note is now cut only at a whole letter, ending in "..",
  and the whole note follows in its own message. Older versions still see the cut note.
- Fix: a raid whose maker lost their officer / raid leader rank, or left the guild, could no longer be changed or
  cancelled for the guild: everyone's addon refused the officer's change. Now it is checked on who made the change.
- Fix: a "not taken" note could lose a letter at its end.
- Fix: in English, the "Ask someone:" label and the grey "Find someone" stayed in Vietnamese (with missing letters)
  after switching from VI.
- Fix: the "In a team: your spec can't be changed" note ran out of the window.

## 1.1.9
- **Change spec** after signing up: the button next to "Cancel sign-up" opens the sign-up form again with your
  picks; Save sends the new spec, role, offspec and note. Where you stand stays (bench, confirmed, your answer).
  Until the raid starts, and not while you're placed in a team (a note says to ask the leader to move you back to
  Confirmed first). Leaders can always change theirs (it replaces their "Change role" button).
- **The red number on the minimap button** counts only the raid invitations waiting for your answer (it also
  counted the raids you hadn't signed up for). Its tooltip says what the number is.
- Fix: after answering Yes on one computer, logging in on another one could ask again ("Waiting to confirm" and
  the letter) - for the whole guild. That computer's old copy of the sign-up was sent as the newest one. Now your
  iLvl / GS / spec are refreshed only 2 minutes after logging in, on the guild's copy; and an answer is never
  undone by an older copy of a sign-up any more.
- Fix: two specs of the same role (Affliction as mainspec, Destruction as offspec) came back as Affliction /
  Affliction after logging in again or answering a letter. A picked spec now stays; your talents only fill in a
  missing one. (Changed your talents? Use "Change spec".)
- Fix: "Offspec: DPS (Destruction)" broke onto two lines in "Your sign-up".
- **Much less guild traffic, faster catching up after logging in** (nothing to see, it all happens behind):
  - a cancelled raid is answered with one message, not with all its sign-ups and teams again;
  - the summary sent at login lists the raids still on first;
  - your raid history isn't sent to you again at each login when it's too long for one message;
  - a newcomer's history (could be 100+ raids) is answered one raid at a time, behind the sender's own messages,
    and shared between the members online instead of sent in full by each of them.
  Measured: with 3 raids on and 20 cancelled test raids, logging in again made the guild send ~600 messages
  (about 10 minutes at the game's pace of about one a second); now ~30. 38 raids of history: 36 messages at each
  login, now none. A newcomer's 100 raids of history with 3 members online: 1200 messages, now 400.

## 1.1.8
- **Continue** (teal button next to "Cancel raid", once the raid has started; GM, officers and the raid's leader):
  plans the raid again on another day of the same lockout: same raid, leader(s), teams, minimum GS and note, the
  name with "(continued)", tomorrow at the same time. "Invite again everyone who was in the team" (ticked) and
  "Also the bench and the confirmed ones": they are signed up again with the same role and asked to confirm;
  a Yes puts them straight back in their old place. Who said no isn't asked. Their letter says which raid it
  continues and the bosses already down. A day after the weekly reset only gets a warning.
- **One card for a raid and its Continue days** ("Day 2/3": the day running now or the next one). On the raid's
  page the date under the name is a drop-down of the days: the days before above it (red once over), the days
  after below it, the day the card shows in green. A day already played that goes on can't be edited, cancelled
  or continued again. Cancelling the newest day cancels the whole chain ("Cancel all"; History keeps the days
  played). The card's tooltip lists the days after it.
- **Ask** (box under the sign-up list, raid still to come; GM, officers and the raid's leader): pick a guild
  member with BNR RTR who hasn't signed up (online or offline; class colour, spec icon, GS, a warning icon for
  their other raids). They are signed up with their known role and get a letter "<who> asked you, as <role>".
  Yes puts them with the confirmed ones (as the "+"); No is as if nothing happened (they leave the list and
  can't be asked again for that raid). The "-" before they answer takes it back. The list opens with a click in
  the box or on the small arrow, scrolls with the mouse wheel and closes with a click anywhere else; a grey
  "Find someone" shows while the box is empty.
- **Sign up with a spec**, not only a role: Mainspec / Offspec show the class's specs as round icons with the
  role in the corner (a druid: DPS (Balance), DPS (Feral Combat), Tank (Feral Combat), Healer (Restoration)).
  Your talents' spec is picked to start with; the offspec can't be the mainspec's pick. Older versions see the
  role and the spec as before.
- **Started raids** sit under their own bar, like "Upcoming raids"; the arrow on it folds them away (remembered).
- **Tooltips**: the raid's full name and the full day and time ("Thursday 17 Dec, 20:00") on the raid cards and
  the raid's page. Long names are shortened on screen, "(continued)" always fits.
- **Letter counters** on the Name ("15/40") and Note ("80/120") boxes of the raid page.
- **The version in use** shows in the title bar, left of EN / VI ("(new: x.y.z)" in orange when someone in the
  guild has a newer one).
- Drop-downs (days, calendar, raid list, leader names, right-click menu) close with a click anywhere else.
- Fix: the red X didn't close BNR RTR's windows during a fight (only Escape did).
- Fix: someone in a team could show "Waiting to confirm" on some screens although they had said yes (a copy
  relayed by a 1.0.x addon, which doesn't send the invite time, could arrive first).
- Fix: the "also this raid this week" warning counted the other days of the same raid.
- Catching up after logging in: the summary sent to the guild holds only the raids still kept, the soonest first.

## 1.1.7
- No more automatic "No": a question still unanswered one hour before the start used to count as No (and
  showed as Declined). Now it just waits until it is answered; the leader sees "Waiting to confirm".
- New version notice in the chat only: when someone in the guild has a newer BNR RTR, one line in the chat tells
  you (at most once per session, however far behind you are). No more pop-up in the middle of the screen.

## 1.1.6
- Take someone off the sign-up list (GM, officers, the raid's leader; right-click a name):
  Signed up -> "Don't take" with an optional note: they leave the list, see "<name> didn't take you for this raid"
  and the note on their raid page (plus a chat line when online), and can't sign up for that raid again.
  Cancelled / Declined -> "Clear off the list": gone at once (signing up again brings them back).
  Other states have no such option. Older versions still show them as "Signed up".
- The same raid twice in a week / two raids at once (one lockout a week, reset Tuesday night):
  signing up asks first and names the other raid(s). In the sign-up list a warning sign with a number shows next
  to the name; its tooltip lists the other raids with their time, leader and state.
- Fewer "The number of messages that can be sent is limited" lines: when someone logged in, many members sent
  them the same raids at once. Now the raid's host answers first and the others step back as soon as someone
  starts; BNR RTR keeps its own pace just under the game's, and a yellow line it still causes is not shown.
- `/rtr net`: what BNR RTR sent since logging in, how often the game slowed it down, and what is waiting.
- Fixed: the raid's name could be missing on the letter (mostly the first letter after logging in). The name now
  uses the addon's own bold font; the letter's font is loaded right after logging in.

## 1.1.5
- The confirm pop-up is now a letter: parchment, the Blades & Roses crest (made by our guild master) over the
  corner, the raid's picture and name in large letters (Playfair Display), the leader's name in bold, larger ink
  text, ✓ Yes / ✗ No / Answer later. It arrives with a turning page and the ready-check bell.
- Answering plays on the letter: Yes = a red ACCEPTED stamp, then a shrinking spell carries the letter to the
  minimap button. No asks again on the letter itself ("You can't come?" Decline / Go back); Decline = a DECLINED
  stamp and the letter fades away into grey smoke.
- Several letters: they come one after another (the next opens when the current one is answered), with "1/3"
  in the top right corner.
- Answer later / Esc: the letter shrinks into a small letter in a corner (left, above the chat). Hover: the crest
  lights up and lists the raids waiting. Click: open the letter again. Drag: move it (the place is kept). A red
  number shows 2 or more. It goes when nothing is left to answer. Still unanswered after 6 hours of play: it shakes
  and rings once.
- Nothing in the way in a fight: when combat starts, an open letter folds into the small letter (a bench /
  "starts soon" notice comes back after the fight), the windows, menus and pop-ups of BNR RTR close, and a BNR text
  box lets go of the keyboard. The open letter never holds any key but Esc.
- The notice on the raid page (next to "Your sign-up") is a small letter too.
- ✓ / ✗ on the buttons: Yes / No don't rely on green / red alone (colour blindness).
- Fixed: a long raid name could be cut short ("Onyx...") now and then.
- Sign-ups that never reached the guild: in a big guild, a member's own sign-up could wait for a very long
  time (or seem lost). Every time someone logged in, an addon holding data the others lacked sent whole raids
  again; the game lets only about one addon message a second through, so the queue never ran out. Now your own
  changes (sign-up, answer, raid) always go first; answers to others come after them, are never queued twice, stop
  being taken on while 30 are waiting, and are dropped when someone else already sent the same raid. When the game
  says "too many", the addon waits a second instead of knocking again five times a second.
- Messages refused by the game are no longer thrown away: in a dungeon, a raid or a fight they wait (in order)
  and go out once you are free. Refused for 10 minutes outside of any instance or fight: a line in the chat says so,
  with the game's code.

## 1.1.4
- Mainspec / Offspec: the sign-up has two tabs above the roles. Tick the Offspec tab to sign up with a second role
  (classes with two roles or more; a class with one role gets a tooltip). "Signed up as / Mainspec: Healer /
  Offspec: Tank". It can't be changed after signing up. The offspec is only shown: counts and auto-fill use the mainspec.
- Spec column: "MS [icon] | OS [icon]", with each spec's icon taken from the talents (members on older versions:
  the role's icon). The tooltip says "Mainspec: Healer - Holy / Offspec: Tank - Protection".
- After signing up with an offspec, a small pop-up asks you to switch to your other talent spec once
  (only while one of your two specs isn't known yet), so the leader sees both.
- Fixed: signing up again after cancelling kept the old Yes / No answer and the place in the team.
  Now it starts over as "Signed up".
- Asking yourself to confirm (or benching yourself) shows the pop-up right away.

## 1.1.3
- Talents of both specs in the gear window: tabs Gear / Primary / Secondary (named like the game's talent window).
  Each spec shows the three trees with every talent's points (3/5), a tooltip on each talent, and
  "Demonology 20 / 31 / 0 (in use)".
- Every member's addon reads its own talents (Forever's talent tree, split back into the three Classic trees)
  and sends them to the guild after logging in, when talents change and when the spec changes. The spec not in use
  is kept from the last time it was active. No inspect needed: leaders see them from anywhere.
- The spec column of the sign-ups now shows the tree in use (e.g. "Affliction" instead of "DPS") and follows
  spec changes. The role stays what you picked.
- /rtr talents: shows what the addon reads of your talents.

## 1.1.2
- Quiet times: no pop-ups, bells or warnings in combat, in a dungeon, a raid, a battleground or an arena.
  The "Will you join?" question, the bench notice, the 30-minute warning, the raid list after logging in and the
  new-version pop-up wait, and show once you are out of all of these.
- Missed messages: when the game hides guild messages from addons (in a fight or an instance), BNR RTR catches up
  with the guild by itself once you are out of combat, and every time you leave a dungeon, raid or battleground
  (at most once every 2 minutes).
- "No answer one hour before the start counts as No" now only applies when the question was really shown to you
  (at least 10 minutes earlier). A question you never saw is shown when you are free and can be answered until the start.

## 1.1.1
### Raids over several evenings
- A raid's card now stays until the weekly reset (the time comes from the game; US realms: Tuesday 15:00 UTC).
  A team that needs several evenings opens the raid again and invites the same people (same lockout).
  At the reset the card goes away by itself, and its history entry is marked "Removed at the weekly reset".
- Raids that already started move under a heading "Started - kept until the weekly reset"; their time shows
  "Started 1d 2h ago" in orange. The login list and the minimap tooltip show only upcoming / running raids.
- Sign-ups stay open after the start, so a leader can still find people.

### Lockouts in the tooltip
- Every addon sends which bosses its player killed this week (after login and after each boss kill).
  Officers and leaders see it in the tooltip of a name: "Barrow Deeps 1/8: Chillhowl", and in red the bosses
  that player killed but the team's leader hasn't. Works for Barrow Deeps, Hyjal Summit and Onyxia's Lair.
- Everything is thrown away at the weekly reset (checked again every time it is shown).
- With the Forever Dungeon Journal installed, raid names are also recognised in other game languages.

### Leaders of raids with several teams
- Each team's leader can now ask members to confirm, use the bench, and drag or add confirmed members into
  their own team (and take them out of it). The other teams stay their leaders' and the officers'.
  Auto-fill and Clear stay with the officers.
- The tab of the team you lead has a crown; raid cards you lead have a crown in the top right corner.

### Team page and sign-ups
- The "+" in the sign-up list is now "Ask to confirm" (the Yes / No question, not a group invite);
  its state is "Waiting to confirm".
- Bench button: orange bench at the end of each name in the Confirmed tab puts them on the bench;
  in the Bench tab the same button with a red X brings them back. Drag & drop still works.
- Each team's leader is always at the top of the team's list.
- Sign-up list order: the team first, then confirmed, waiting, bench, signed up; those who said No go to the end
  (only cancelled sign-ups after them).
- Right-click on a name: "Whisper". Everyone can right-click names in the sign-up list (whisper, view gear).

### Raid editor
- One tidy row per team leader ("Team 2  [name]  status"); Min GS moved next to the name.
- With the leader box empty, the guild's Raid Leaders come first in the list; GM / Officer / Raid Leader
  shows in grey after each name. An empty leader box can't be saved any more.
- Fixed: an empty leader box of a team showed no warning. Fixed: with 5 teams the info line covered the time.

### Gear window
- Asks for the newest gear by itself (every 30 seconds, 4 times, while the member is online);
  the "Ask again" button is gone.
- Shows whether the member's BNR RTR answers: "working", "last heard 2 h ago (combat / instance?)",
  or "never seen (maybe not installed)".

### Guilds
- Each guild has its own raids, history and lockouts: a character in another guild (or none) on the same
  account doesn't see them (and never sends them to its own guild). Without a guild the planner is empty
  and says so. The data saved by 1.1.0 moves to the guild it belongs to.
- History is kept 60 days (was 90). The attendance in the tooltips counts the same 60 days.

## 1.1.0
### Raids of several teams
- One raid can run as 2-5 teams at the same time, each with its own leader. Everyone signs up once; officers put
  the confirmed members into the teams. Each team's leader invites their own team and gives the lead.
  Only officers make raids of several teams.
- The sign-up list shows each member's team, the raid card "3 teams 24/30", and the history one line per team.

### Invite, confirm, then build the team
- "+" in the sign-up list now invites: the member answers Yes / No. Only who said Yes shows on the team page.
  Declined and unanswered members never show there, and aren't counted in the numbers or the roles.
- Team page: two columns. Left: tabs Confirmed / Bench. Right: a tab per team, with that team's leader and Team GS.
  Drag a name onto a column or a tab.
- Auto-fill fills every team by role and keeps the teams' GearScore even. The leaders stay in their team.
- New status "In team". No bench button in the sign-up list any more (the bench is a tab on the team page).

### More
- The raid's leader(s) must have BNR RTR: a red X under the box when their addon was never seen.
- Edit is now a small pencil right after the raid's name.
- Right-click a name: "Invite to Group" (also from the sign-up list for leaders and officers).
- New version notice: when someone in the guild has a newer BNR RTR, you get a message once to update it.
- The role icons next to "Team x/y" above the sign-up list count the team.
- One invite into a small party no longer turns it into a raid.
- Fixed: "AddOn tried to call the protected function" when opening the window. The game blocks reading the
  Guild Information text, so the "rtr:N" setting is gone: officers are the Guild Master, the rank under it
  and ranks named "Officer".
- Everyone in the guild should update: older versions don't understand invites and teams of 1.1.0.

## 1.0.1
- The raid's leader is now always in the team as confirmed: signed up for them when the raid is made or the leader changes
  (their own addon then puts in their real spec and gear). The leader can't be taken out of the team or decline;
  in their own sign-up box "Cancel sign-up" becomes "Change role". To step out, an officer picks another leader.
- Raid Leader rank: makes raids that they lead themselves (the leader can't be changed) and edits, cancels and builds
  the team only of their own raids. Officers and the Guild Master keep full rights over every raid.
- A leader of another rank (picked by an officer) no longer sees Edit and Cancel raid: they build the team only.
- Fixed: errors in dungeons and raids when a guild member came online or went offline during combat
  (the game hides some messages from addons in combat; they are now skipped).

## 1.0.0 - first release
- Raid calendar for WoW Forever: Barrow Deeps (10), Hyjal Summit (20), Onyxia's Lair (40).
  Each raid in the list shows its time, sign-ups, team size and leader.
- Officers (Guild Master, Officer, ranks named "... Leader") plan raids with a leader, day (calendar), time,
  minimum GearScore and a note. Every member's addon checks the maker's guild rank.
- Members sign up with their role (only roles their class can play) and gear: average iLvl and GearScore
  with the same formula as GearScore (Forever), sent by the addon on sign-up, gear change and login.
- Gear window like the character sheet: item levels, missing enchants. Open it with the magnifier
  or by double-clicking a name.
- The leader adds members to the team (+) or the bench; members confirm Yes / No / Answer later
  (pop-up, bell, blinking taskbar icon). No asks once more. No answer one hour before the start counts as No.
- Team page: drag & drop, team size limit, team GearScore, online only filter, Give lead.
  Auto-fill: pick how many tanks, healers and DPS, then the team is filled by GearScore
  (skips offline / declined members).
- Invite All: players already in your group go into the team as confirmed (signed up for them if needed,
  players from outside the guild marked with a warning sign), then the rest of the team is invited.
  A green check shows who is in your group.
- Offline members show faded.
- Small list of upcoming raids after logging in, once every 12 hours (can be turned off).
- 30-minute warning before the start.
- Raid history: who came, who didn't, who joined instead, who made / cancelled the raid.
- Live online / offline dots. English / Tieng Viet. Own icon.
