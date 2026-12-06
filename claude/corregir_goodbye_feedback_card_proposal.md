# Pending proposal: the feedback card at a chat's goodbye (6 Dec 2026)

**Status: decided 6 Dec 2026 as B3b.** The decision is recorded in `claude/corregir_decision_log.md` (B3b) and the build steps in `claude/corregir_reset_brief_and_build_plan.md` (slice 4, steps 4.5a, 4.5b, 4.6 and 4.7; waves 8 and 9). This file keeps Andrew's note and each question and answer word for word, for reference. Where it and the decision log differ, the decision log wins. The step names G.1a, G.2, G.3 and G.1b in Claude's original overview below became 4.5a, 4.6, 4.7 and 4.5b, so they are not confused with the games' stage G.

## Andrew's answers

1. **What happens to Build step 4.2 (the strip, PR 244, merged 6 Dec 2026).** Asked 6 Dec 2026: "What should happen to the strip you just tried?" Andrew chose **"Merge it as it is"**: the strip goes into the app for now and the next build steps go ahead; the goodbye card is built later as its own steps and replaces the strip.
2. **Pop-up or a card in the chat.** Asked 6 Dec 2026: "How should the feedback offer appear when you say goodbye?" Andrew chose **"A card in the chat"**: it shows up as a last message from the app under the partner's reply; the chat isn't blocked, and the card is still there when the chat is reopened.
3. **How often the quiet check runs.** Asked 6 Dec 2026: "How often should your messages be checked quietly during a chat?" Andrew chose **"Every two or three messages"**: the check runs in the background after every two or three of the learner's messages, or after a pause (about 0.6 to 1 cent for a ten-message chat).
4. **"Checking…" first.** Asked 6 Dec 2026: "Should the card appear straight away at the goodbye, saying 'Checking…'?" Andrew chose **"Yes, show 'Checking…' first"**: the card appears the moment the goodbye comes, saying "Checking…", and fills in with the counts and See feedback a few seconds later.
5. **When nothing is found.** Asked 6 Dec 2026: "Should the card still appear when the check finds nothing to correct?" Andrew chose **"Yes, say nothing was found"**: the card fills in with something like "Nothing to correct in this chat" and a Dismiss button. This changes B3 decision 1, which said there is no strip when nothing was found.
6. **How a goodbye is spotted.** Asked 6 Dec 2026: "How should the app tell that a goodbye has been said?" (options: the partner marks each reply that closes the chat, or the app looks for goodbye words). Andrew answered in words, 6 Dec 2026 10:27 UTC: "The AI judges on known phrases that would indicate a finish and not sure why hasta luego wouldn't be included???? Don't overcomplicate it, initiated endings, should be fairly easy to identify as opposed to anything ambiguous." Claude's reading, given to Andrew to correct: the partner marks a reply as the end when either side clearly signs off with a known goodbye phrase, "hasta luego" included; nothing clever for ambiguous cases. (Claude's earlier example of a "hasta luego" that isn't a goodbye was a poor one.)
7. **Leaving without a goodbye.** Andrew asked, 6 Dec 2026 10:27 UTC: "A chat that is closed without a goodbye also generates the feedback, so maybe the same happens with the card?" Asked: "Should the card also appear when you leave a chat without saying goodbye?" (option: yes, waiting at the bottom of the chat when it is next opened). Andrew answered in words, 10:29 UTC: "Yes on reflection it simplifies the flow and adds a simple anchor point throughout chats that maybe stop and start." This replaces his earlier "Obviously if the user just quits the chat with no indication the nothing happens."
8. **When it is built.** Asked 6 Dec 2026: "When should the goodbye card be built?" Andrew chose **"Alongside the last games step"** (10:51 UTC): three steps join wave 8 with the games' language setting, and the goodbye mark in the app follows in a new wave 9.

## Drafts

Draft screens of the card in the chat, for Andrew to approve before anything is built (6 Dec 2026): https://claude.ai/artifact/4eL6jwxJjuqkW87TtsPabC. Four screens: goodbye said with "Checking…", the check back with counts, See feedback and Dismiss, nothing to correct, and the card waiting when a chat left without a goodbye is reopened.

Andrew's notes on the first drafts, 6 Dec 2026 10:40 UTC (word for word): "The card is overly large. "The Feedback on this chat" should be changee to "See feedback" Make the message bubble twice the size and tappable rather than wrapping see feedback in a large pill. Remove the subtitle 3 isssues, 2 suggestions and just use the coloured pills. Dismiss should appear at the end of the row with "See feeback". Also I think I need to update the behaviour as if it is tapped then the card is removed from the chat. Otherwise there isn't any need to dismiss as the user can just leave the chat as the card isn't blocking anything"

The drafts were redrawn the same morning with these changes. Claude's reading of "twice the size": the "See feedback" heading made larger (20 instead of 12 points), with the whole card as the button. Tapping the card opens the feedback and takes the card out of the chat; Dismiss stays at the end of the row.

Andrew, 10:43 UTC: "That is fine. And what about my idea to remove the card from the chat on dismiss? Is that the right approach?" Claude agreed that the card goes once tapped, and suggested it also goes when the learner sends another message after it (a new card comes at the next goodbye or on leaving). Asked "Keep the Dismiss button on the card, or drop it?": Andrew chose **"Keep Dismiss"** (10:49 UTC): Dismiss stays at the end of the row, to clear the card without opening the feedback. Asked "Should the card also go when you carry on chatting after it?": Andrew chose **"Yes, remove it"** (10:50 UTC): sending another message takes the old card away; a fresh card comes at the next goodbye or on leaving. **Andrew approved the drafts at 10:50 UTC** (decision card "Approve the card drafts as they are now?": "Approve the drafts"), version 1796553686-9031 of the canvas.

## Checked against the code (6 Dec 2026, main at ede6e77)

- **The unexpected History card.** Confirmed from the code: a chat's History card is dated when its check ran, not when the chat happened (`SittingCheck` passes the time of the check, and a new card takes it as its date). Two things check an older chat without the learner being in it at that moment: leaving any older chat (from step 4.1, every message never checked before goes, which for a chat from before step 4.1 is the whole chat), and starting a sixth chat, which deletes the oldest and checks its unchecked messages in the background. Either gives a card dated today for a chat from an earlier day. Opening the card shows which chat it is.
- **The "muito" message.** Leaving the chat does start the check (`ChatScreen.dispose` calls `learnerLeft`, which runs the check on any chat with a learner message). The result goes on that chat's History card a few seconds later. Two cases where it would not: the app was closed from the app switcher rather than by going back out of the chat (then the messages wait for the chat's next check), or the check failed (no connection). If the card exists and says "Nothing to suggest", the check itself missed "muito", which is a problem with the check (step 4.1), to be looked at separately.

---

## Andrew's note, as pasted on 6 Dec 2026 (word for word)

Corregir: the feedback card at a chat's goodbye (6 Dec 2026)
Status: raised by Andrew on 6 Dec 2026 after trying Build step 4.2 (the strip) on his phone, in the "Corregir Build check" session. Not yet in the repository. What Andrew said is quoted word for word below. Everything not in quotation marks is Claude's reading or Claude's suggestion, and is marked as such. Before the build can pick anything up, the parts Andrew confirms need to go into `claude/corregir_decision_log.md` (as a revision of B3, step 7) and `claude/corregir_reset_brief_and_build_plan.md` (section 3 and the Build waves table) on main.

### Where this started

The daily check-in reported that the 08:01 build run of 6 Dec 2026 opened one pull request, Build step 4.2, "the strip", on the branch `claude/build-step-4-2-strip` (commit f04c102). It is not merged. It is the last step of wave 5. L.8a, L.9 and L.10 are merged.

What 4.2 does, read from the code on that branch:

* The strip appears only when the partner's reply ends a sitting while the learner is in the chat. In the code (`SittingCheck.replyEndsSitting`), that means the reply at exactly the learner's tenth exchange (the soft goodbye, `exchangeCount == softGoodbyeExchange`) or the sign-off at the size limit (`chat.hasEnded`).
* That reply starts the check of the learner's messages that have not been checked yet. When the check comes back with something, the strip shows "N issues, N suggestions from this chat", See, and a cross. If the check finds nothing, or fails, there is no strip.
* Leaving the chat also starts a check, but it never shows a strip. The result only goes on the chat's History card.
* An older chat already past its tenth exchange will not show the strip at the goodbye again. Only the size limit would bring it up.
* The wait comes from the check itself. The final E.3 sweep measured the two-step check at about 3.3 seconds and 0.20 cents per check, and that time comes on top of the partner's goodbye reply.

### What Andrew said, in order

1. On seeing a chat card he didn't expect on History:
"Can you provide me with a visualisation of the addition as a the app seems to have created a new chat for today that I didn't have with a no suggestions text label in the bottom corner of the chat history card. Is that the change you are talking about? Or should this change appear in the actual chat?"
Claude's answer: that card comes from steps 4.1 and 4.3, which are already merged, not from 4.2. The check after a sitting gives a chat a History card, and a card with nothing found shows "Nothing to suggest". The card is probably dated when the check ran, not when the chat happened. Claude sent a picture of both: the History card, and the strip above the Message field.
2. "Okay but that needs to be completely new chat or will it also apply to previous chats"
3. "Okay so this is like a pop up at the end?"
4. "Well I just opened a chat entered a few messages, one with a clear error substituting muito for muy and nothing appeared."
5. "No I working my phone from that branch"
Claude's answer: with the 4.2 branch installed, the strip still needs the partner's goodbye at the tenth message. A few messages never bring it up.
6. After completing a chat to the goodbye:
"Okay I completed a chat and the lag between the end of the chat and strip is noticeable and not particularly useful. I could have left the chat before it appeared. It also seems somewhat redundant as unless you do at least 10 messages it never appears. I think the idea is sound as a quick summary and quick access to the feedback but in practice its slow and very specific to the the 10 messages scenario. So not sure it's adding anything to the overall experience. It may be better as a pop up or an in chat reference that offers the opportunity to see feedback or dismiss directly when a goodbye is signalled at any point in the chat, rather than just the 10 message scenario, a delay for processing would then seem more acceptable and more valuable as it occurs at any point. Obviously if the user just quits the chat with no indication the nothing happens. Please feedback on that idea?"
7. On Claude's suggestion to check messages quietly during the chat:
"Okay the checking quietly seems like the correct idea as long as that doesn't slow the actual chat down?"
8. "Okay can you provide the overview of how many steps that would require?"
9. "Make it a detailed note that outlines the plan. Quote me directly. Don't summarise my decisions."

### Questions still open for Andrew

These are Claude's suggestions from the conversation. Andrew has not answered them yet.

* Pop-up or a card in the chat. Andrew offered both: "a pop up or an in chat reference". Claude suggested a card in the conversation, like a last message from the app, because it doesn't block the chat, can't be lost with one tap, and is still there when the chat is reopened.
* Batches. Claude suggested checking in small batches (after every two or three new messages, or after a pause) rather than after every single message. Batches cost less, and the check sees several messages together, which it needs for some mistakes (such as agreement with something said earlier).
* "Checking…" first. Claude suggested the card appears the moment a goodbye is spotted, saying "Checking…", and fills in when the check comes back.
* When nothing is found. Claude suggested the card still appears, with something like "Nothing to correct in this chat". B3 decision 1 says there is no strip when nothing was found, so this would change that too.
* How a goodbye is spotted. Claude suggested the partner says whether each reply closes the chat, as part of the reply it already writes, rather than the app looking for words such as "adiós". That would cover the learner's goodbye at any point, the partner's goodbye at the tenth exchange, and the size-limit sign-off in the same way.
* What happens to 4.2. Claude suggested merging 4.2 as it is, so wave 6 is not held up, and building the change as new steps. 4.2 also moves saving a point into one shared function, used by History and by the card opened from the strip, which stays useful. The other choice is to hold 4.2 and make the change on its branch, which delays wave 6. *(Answered 6 Dec 2026: merge it as it is. See "Andrew's answers so far".)*
* A draft first. Claude suggested the card is drawn as drafts for Andrew to approve before anything is built, as with R.1 to R.3.

### How the change would read once Andrew confirms it

Proposed decision, B3b (6 Dec 2026, from Andrew after trying step 4.2; revises B3 decision 1 of step 7). Only the parts Andrew confirms should go in.

* The feedback offer at the end of a chat no longer depends on the tenth exchange. It comes whenever a goodbye is signalled at any point in the chat. Andrew: "directly when a goodbye is signalled at any point in the chat, rather than just the 10 message scenario".
* It offers the chance to see the feedback or dismiss it. Andrew: "offers the opportunity to see feedback or dismiss". Pop-up or a card in the chat: open.
* If the learner leaves without a goodbye, nothing is shown. Andrew: "Obviously if the user just quits the chat with no indication the nothing happens." The check on leaving still adds to the History card, as now.
* The learner's messages are checked quietly during the chat, so the result is ready, or nearly ready, at the goodbye. Andrew: "the checking quietly seems like the correct idea as long as that doesn't slow the actual chat down". The condition is part of the decision: the checks run in the background, alongside the partner's reply, and must never hold up sending a message or the partner's reply.
* Cost (Claude's estimate from the E.3 figures): about 0.20 cents per check. Checking every message of a ten-message chat comes to about 2 cents, against one check at the end. Batches of two or three bring that down to roughly 0.6 to 1 cent.

### Proposed steps (Claude's overview, for Andrew to confirm)

Four build steps over two waves, after an approved draft.

Before building: the drafts. The card (or pop-up) in the chat in each state: "Checking…", the counts with See feedback and Dismiss, and nothing found (if Andrew wants that state). Nothing is built until Andrew approves them.

First wave (three steps that don't depend on each other)

1. G.1a, the partner's goodbye flag, test program only. The partner prompt is changed so each reply also says whether it closes the chat. The change is made in the existing test program, `test/partner_prompt_harness.dart`. Andrew runs it on his Mac, with the key read from `OPENAI_API_KEY` or `.env` and never from a file in the repository. He checks that the flag catches goodbyes from either side at any point, without false alarms mid-conversation (for example a "hasta luego" that isn't a goodbye). Same pattern as P.12a and L.8a.
2. G.2, quiet checking during the chat. The check after a sitting also runs in the background after a batch of new messages, or after a pause. It reuses `SittingCheck`, which already queues checks per chat and sends only messages not yet checked. Everything from one sitting stays one block on the chat's History card, not one block per batch. Nothing visible changes in the chat. It must not slow sending or the partner's reply. Offline tests with a stand-in check: batching, one block per sitting, a failed check leaving messages for the next one.
3. G.3, the card in the chat, in place of the strip. The 4.2 strip is replaced by the approved design. It appears straight away at a goodbye with "Checking…" and fills in when the check comes back. See feedback opens the chat's History card, and Back returns to the chat. Dismiss closes it for good, as the cross does now. At first it is triggered by the endings the app already knows: the tenth exchange and the size limit.

Second wave (one step)

4. G.1b, the goodbye flag in the app. Once Andrew is content with G.1a's results, the partner client reads the flag, and any goodbye at any point brings up the card.

Where it could go. Wave 8 has only L.6, so G.1a, G.2 and G.3 could join it, with G.1b in a new wave 9. Or the four steps could make up waves of their own after wave 8. Andrew to decide.

What Andrew would try on his phone once built: a chat where he says goodbye after three or four messages; a chat that reaches the partner's goodbye at the tenth message; leaving a chat without a goodbye (nothing should appear); typing quickly during the chat to confirm the partner's replies are no slower.

### Also seen, not part of this change

* The unexpected History card. A chat card dated today with "Nothing to suggest", for a chat Andrew didn't recognise. Claude's reading: probably an earlier chat whose messages were checked today, since cards look as if they take the date of the check. Not confirmed. Opening the card shows which chat it is.
* The "muito" message. Andrew's chat with "muito" in place of "muy" was left before the goodbye. Leaving should have checked it and put it on that chat's History card. Whether the card shows it is not yet confirmed. If the card says "Nothing to suggest", that is a problem with the check (step 4.1) and should be looked at separately.

