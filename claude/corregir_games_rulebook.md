# Corregir games rulebook

**This file is the only authority for how the games in Corregir's Learn tab work.** Written 5 Dec 2026 at Andrew's request. Nothing in old code, the games repo, the ChatGPT games prompt, the handover note, the decision log or the brief overrides it. Where any of them says something different, this file wins. Where this file says nothing, or a point is listed under "Open questions" at the end, **do not decide it: ask Andrew** and leave the point unbuilt until he answers. Do not fill a gap with a "reading", a default or a proposal.

Changing this file: only from Andrew's own words, in a pull request that quotes them and the date. Every build step, prompt and screen for the games must be checked against it, and a pull request description must name any rule here it touches.

## Where these rules come from

There is no single outline document in the Spanish Companion Games repo (`Thow76/spanish_companion_games`): its only written notes are the README (the stage ladder, the sentence ordering window, the matching check). The "Spanish Games Build Plan", "UI spec" and "Next Stage Notes" its pull requests mention were never committed to that repo. The rules below are therefore gathered, keeping Andrew's wording as close as possible, from:

1. **The ChatGPT "Spanish Practice Games" prompt**, Andrew's own text (`claude/spanish_practice_games_prompt.md`): the GAMES, Options, QUESTION PRESENTATION, CHECKING, FEEDBACK, FOCUS AND HINT and STYLE parts. The sheet, session-building, Key Language, vocabulary summary and export parts do not apply in the app.
2. **The games repo README** (stage ladder, ordering window, matching check), as built and merged by Andrew.
3. **Andrew's own words in the handover** (`claude/spanish_games_handover_to_corregir.md`, section 2, the lines marked "Andrew" only; the lines marked "Proposal" are not rules).
4. **Andrew's decisions G6, G6a and G7** in `claude/corregir_decision_log.md`, only where they are his words or his choice on a card (not "Claude's reading").
5. **Andrew's decisions of 5 Dec 2026**, which win wherever they differ from 1 to 4. They are marked **(5 Dec)** below.

## 0. Which mistakes the games use

Mistakes saved in the app. Andrew is retiring the old Test Review sheet (Andrew, 5 Dec 2026: "I'll probably be retiring the actual sheet and just focusing on the errors that have been created, that the app itself has done now"). Do not shape the games' rules around the sheet's old records.

## 1. What the games are for

The games take a set of Andrew's own corrections **through a series of stages, to solidify and consolidate the learning**. The same mistakes go through every stage together. A stage is not a chance to try different questions or new material.

## 2. Where the questions come from (5 Dec)

- **ChatGPT (an AI call) writes the questions**, as in the original games.
- **Fixed rules in the code decide only how much of the sentence is shown** (ChatGPT used to cut phrases off at odd points, losing context) **and which words are marked**. **The AI only marks the phrase; the code finds the complete sentence that contains it and shows that whole sentence, never starting or ending part-way through** (Andrew, 5 Dec 2026: "the AI highlights a phrase, and then the code determines that full sentence that is represents that phrase is then represented in the question, rather than like starting halfway through the phrase, cutting off the end, cutting off the beginning, which was quite frustrating sometimes for context"). This replaces the old window of 6 words either side of the change. Sentence ordering shuffles only a window of 8 words around the corrected words, with the words before and after fixed (games README).
- **Every stage uses his own sentence, for the same mistakes. No new or invented example sentences anywhere** (both Fill the gap stages, Spot the error and Sentence ordering included). This replaces the original prompt's "use a new sentence on the same pattern, labelled (new example)", and anything in the companion repo, the brief or old code that says otherwise. The AI never rewrites his sentence.

## 3. The stages, in order

A mistake climbs one stage at a time. **A round plays one stage at a time** (5 Dec): the group's current stage only.

| Stage | Game | What he sees |
| --- | --- | --- |
| 1 | Choose a correction | His sentence, the problem words in bold, three or four options |
| 2 | Fill the gap with options | His corrected sentence with a gap where the mistake was, three or four options |
| 3 | Repair | His sentence, the problem words in bold, a focus line; he types the correction |
| 4 | Fill the gap, typed | His corrected sentence with the gap; he types the answer into one blank per word; no Spanish verb in brackets; a hint after a wrong first try |
| 5 | Spot the error | His own sentence, nothing marked, either with the mistake or already corrected; he says correct or incorrect, and if incorrect the wrong phrase is highlighted and he types the correction; he can ask for a hint |
| 6 | Sentence ordering (moved before translation, 5 Dec) | His corrected sentence shuffled into word tiles |
| 7 | Translation (last stage, 5 Dec) | The English of the one sentence the mistake sits in, with the mistake's part highlighted; he translates the whole sentence or just that part |

Sentence ordering moves to the stage before translation (Andrew, 5 Dec 2026: "I need to swap the stages. So word order becomes the stage before translation"). This replaces the earlier order (translation sixth, then a final round of Sentence ordering and Matching). Matching is no longer a stage (see below). After the last stage is passed, the mistake is retired.

### The games, in the original's words (adjusted only by 5 Dec)

- **Showing his wording.** Show his original wording with the specific problem word(s) in bold. For an omitted word, bold the surrounding words and say in the instruction that a word is missing; do not use a blank.
- **Choose a correction.** Three or four replacements for the bold part, exactly one of them right. Do not include his unchanged original as an option. For a missing word, offer full replacement phrases.
- **Repair.** He types the corrected version of the bold part or the whole sentence.
- **Fill the gap.** The sentence with ___ and three or four options, exactly one of them right (stage 2); or typed for verb forms (stage 4).
- **Fill the gap, typed: one blank per missing word, sized to that word.** Every word the answer needs has its own blank line, as long as the word is in characters, so he knows how many words to recall and roughly how long each is (Andrew, 5 Dec 2026: "it would help if for that Fill the Gap, every word that's required has a line representing it, and representing its kind of length as well in terms of characters").
- **Fill the gap, typed: no Spanish verb in brackets; a hint after a wrong first try.** Giving the Spanish verb defeats the recall. After a wrong first answer a hint is offered: the equivalent verb or word in English where possible, otherwise a hint guiding towards the answer (Andrew, 5 Dec 2026: "it seems a bit self-defeating if you literally put the verb in there, as it is about recall, then that would be another one where a hint can be, an option if they don't get their answer right the first time. Maybe in English rather than the Spanish. So instead of giving the verb in Spanish, give the equivalent verb in English, or equivalent word where it is possible in English. Otherwise, a hint guiding them towards the answer is sufficient."). This replaces the base verb in brackets.
- **Spot the error.** Another go at the same mistakes: his own sentence, nothing highlighted, shown either with the error in it or already corrected. Because the error is not shown, **he can ask for a hint here** (Andrew, 5 Dec 2026: "it should be an iteration of the other of the errors… this would be one that has a hint, because if the error is not highlighted or not shown, then they maybe can ask for a hint at that point"). How it plays (Andrew, 5 Dec 2026): "you either decide it's correct or incorrect, and if it's incorrect, you have to then put in the correction. If you guess it's incorrect, then it should highlight the particular phrase that's wrong, and you need to correct it. If it's correct, you just click correct, and it agrees with that, and you move forward." About one in three is shown already corrected, as the original has it (**to review later: Andrew is not sure about this proportion**).
- **Sentence ordering.** The sentence with its words shuffled; do not display the ordered answer before he replies. **Each word tile is only as wide as its word, and the tiles wrap onto the next line**, so a short word such as "la" never fills the screen and a sentence fits without scrolling (Andrew, 5 Dec 2026: "I need the containers to wrap to the actual word, and then they're just, then they fit on the below, because at the moment a word like la is taking up a full page").
- **Matching is taken out of the stages, for now.** It is kept only as a note for a possible standalone game, perhaps in Free play, for practising things like prepositions and verbs; Andrew may decide on that later (Andrew, 5 Dec 2026: "I don't think matching's necessary within the games. It could be something that's useful for that could maybe just be a standalone game… if we take it out for now and mark it down as a note for possible standalone games that just allow users to practice certain things like prepositions and verbs. And that might go in the free play section"). The original's rules for it (four or five pattern pairs, never with fewer than four genuine pairs, never padded) stay on record for that game.
  - **What Matching was for: Andrew's rule bank** (the Rules tab of the Test Review sheet, read 5 Dec 2026; the games repo README describes how rounds were checked against it). Each rule has one slot per pair, and every pair must start from an approved start:
    - **Present subjunctive after "Espero que"**: slot 1 present subjunctive (the target), starts Espero que, Ojalá, Quiero que, Es importante que, Me alegra que; slot 2 present indicative (contrast, never negative), starts Sé que, Creo que, Es verdad que, Estoy seguro de que, Me parece que; slot 3 preterite, starts Ayer, La semana pasada, El sábado pasado, Anoche; slot 4 imperfect, starts Cuando era pequeño, De niño, Antes siempre, Todos los veranos.
    - **Verb + preposition**: slot 1 verbs that take en (pensar, confiar, insistir, consistir, fijarse); slot 2 de (depender, acordarse, olvidarse, darse cuenta, tratar); slot 3 con (soñar, contar, casarse, quedar); slot 4 a (empezar, aprender, ayudar, atreverse).
- **Options (Choose a correction and Fill the gap).** Exactly one option is right. Every other option must be clearly wrong in that sentence (wrong form, preposition, article or agreement). Never use a synonym or another acceptable wording as a wrong option. If two wordings would both be right, use one in the options and leave the other out.
- **Translation (G7).** Only the highlighted part is marked, against the saved correction. No alternative versions: the game is recalling the original correction, not offering an alternative version ("avoid endlessly litigating the same phrase").
- **Every mistake gets a translation question; none skips stage 6.** There is always a way of saying it in English. Where the structure or phrase has no word-for-word English equivalent, the question gives the natural English equivalent and points out that difference (Andrew, 5 Dec 2026: "it's not a word-for-word translation. Sometimes it's about understanding what each language substitutes or says for the same thing. And so it's maybe a case of highlighting when those issues are."). This replaces the earlier rule that a mistake with no stored English version gets no translation question. The English comes from the English version the app already writes, with its highlight, when a mistake is saved (Andrew, 5 Dec 2026: "when the error is recorded, there should be an English version generated"; checked in `save_correction_use_case.dart` the same day). **If a mistake has no English version, a fallback step generates it** (Andrew, 5 Dec 2026: "yes a fallback step of generating the English if nothing exists is fine").
- **Translation shows the full sentence the mistake sits in, with the phrase highlighted, not the whole message.** He can translate the whole sentence or just the highlighted phrase (Andrew, 5 Dec 2026: "they get the full sentence for that, where that particular phrase or word occurs, and they can translate the whole thing, or they can just translate that particular word. So the full sentence with it highlighted would be better"; his example was a 200-word message with one error in the middle).
- **More context on request, in translation and in every game without options on screen** (Repair, typed Fill the gap, Spot the error): buttons let him ask for the full paragraph or the full message when he is struggling (Andrew, 5 Dec 2026: "more context can be asked for… a full paragraph or full message, that can maybe be buttons that can be asked… And that should maybe be something that all the games that don't have specific options use").
- **Translation: an optional hint for things English does not mark.** If he is struggling, he can tap to see a hint for the point English has no equivalent for, such as masculine and feminine, or the subjunctive (Andrew, 5 Dec 2026: "the translation exercise kind of needs to highlight issues that can't be picked up that aren't equivalent, for example, in English. So masculine and feminine being an obvious one… Things like the subjunctive may be necessary given that English doesn't really have those structures. So it's maybe a case of just defining a list of hints, or maybe giving the user the option to look at a hint if they're struggling to identify the issue."). Which points are on that list: see open question 1.

## 4. How each question is presented

- "Question X of N", a label "Grammar error · <plain-English category>" or "Language note · <plain-English category>", a short concrete instruction, then the Spanish.
- Understandable labels such as Prepositions, Verb forms, Articles and agreement, Missing word, Word choice or Sentence structure. No jargon and no label that reveals the required construction: never put the answer pattern above the question. Explain the pattern only after the answer.
- No answers revealed before he replies.
- **Focus and hint** (stages 1 and 3). Written as a tutor would say them out loud: plain, everyday English, short, pointing at the words in his sentence. Focus: 6 words at most, saying what to look at, not the rule. Hint: one short question or sentence, 12 words at most, that nudges without giving the answer. The only grammar words allowed are masculine, feminine, singular, plural, past, present and subjunctive. Never the answer, the corrected words or an option in either. **Every Repair question must have a hint**: a Repair question without one "would be a failure of the app" (Andrew, 5 Dec 2026). If the hint is missing, the app asks ChatGPT again for it, as with the English fallback (proposed to Andrew and answered "yes", 5 Dec 2026). This replaces the original's "if you cannot write a plain hint, leave it empty".
- **A hint is only for games where the answer is not on the screen** (Andrew, 5 Dec 2026: "the hint is just there for when the answer is not available on the screen"). So Choose a correction and Fill the gap with options get no hint and no second try.
- **Repair:** the focus line above the question; the hint once, after a wrong first try, then he tries again. **A right answer after the hint counts as not passed** (5 Dec, as the original; Andrew reviews this after using it).
- Plain UK English instructions and feedback, Spanish for exercise phrases and answers. No emoji, praise, long explanations or technical labels.

## 5. How answers are checked (5 Dec)

**Only the highlighted (bold) part is checked, and strictly: capitals, spaces, punctuation and accents all count.** The surrounding text does not matter. This replaces the original's "trim spaces, ignore case and final punctuation" and its "accept every grammatically correct alternative".

## 6. What he sees after each answer (5 Dec)

On the result itself, not behind a link:

- **Correct** or **Not quite**;
- **the corrected sentence**;
- **the rule** (the pattern, briefly) and its meaning in English;
- **the full paragraph or message the mistake came from**, for context ("errors can feel disembodied"). Mistakes imported from the old Test Review sheet only have the phrase, so for them this is left out;
- for a wrong answer, what he wrote, with the correction.

## 7. Groups and progress

- **Two modes, Free and Guided** (handover). **Free is practice only**: nothing played in Free changes a mistake's stage (G6).
- **Guided groups**: "you select a group of errors which can be handpicked or grouped by type / subtype". Sizes 5, 10 or 15 are **the most a group holds**, always offered; a group holds whichever is smaller, the chosen size or the number waiting; above 15 the app suggests a split (two groups for 16 to 30, more above) (handover, G6a).
- **A group is chosen once and goes through every stage together, and passes as a whole** (5 Dec): "you need to complete all the answers in that group successfully"; 9 of 10 does not move on until the last one is right. **There is no "one kind for stages 1 to 3, mixed from stage 4" default**; the learner's choice of one kind or mixed is made once when the group is made (5 Dec).
- After an unsuccessful finish he can **try again straight away, with only the ones he got wrong** (handover).
- **Three wrong answers in a row** (the first round and two retries): a dialogue asks whether to move the mistake into a revision group so the group can proceed. **If he says no, it stays in the group** (5 Dec).
- **A wrong answer never drops a mistake back a stage in Guided play** (G6: the revision group is "at the same stage", "it does not drop back a stage"). The old sheet's drop-back-and-lock rule does not apply. A stuck mistake goes to the revision group only through the three-wrong dialogue above.
- **Revision group**: at the same stage; playable once 5 have built up there (G6).
- **Spaced stages**: after a group passes, its next stage opens after 1 day, 2 days, 4 days, a week and two weeks (the numbers sit in one place in the code), with a notification (G6). One reminder a day at a time he sets, 6 pm to start, only on days a group opens (G12).

## Open questions (not covered by Andrew's rules: ask, do not guess)

1. **The list of points that get a translation hint.** Proposed to Andrew on 5 Dec 2026, not yet confirmed: gender agreement (masculine and feminine), the subjunctive, formal and informal "you", ser and estar, por and para, and which past tense (preterite or imperfect). The question-writing AI call would pick the matching item for each mistake. Until Andrew confirms or changes the list, build only his own two examples (masculine and feminine, the subjunctive).
2. **Very long sentences.** The games fix (pull request 241) cuts a sentence of more than 40 words at a comma. Andrew's rule is the whole sentence; whether a cut is allowed for very long sentences is not his yet. Pending his confirmation.
3. **When Spot the error's context buttons appear.** Pull request 241 shows them only after "It needs fixing", so the message does not give the answer away. Andrew's rule says the games without options get the buttons, but not when. Pending his confirmation.

Every other gap found on 5 Dec 2026 was answered by Andrew and is written in above. Anything new that the rules above do not cover goes here, and is asked of Andrew, never guessed.

To review later, after Andrew has used the games: Spot the error's "about one in three already correct" proportion, and Repair's "right after the hint counts as not passed".
