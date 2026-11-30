import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/core/enums/language.dart';
import 'package:spanish_correction_app/features/corrections/data/file_correction_repository.dart';
import 'package:spanish_correction_app/features/corrections/domain/correction_item.dart';
import 'package:spanish_correction_app/features/corrections/domain/correction_response.dart';
import 'package:spanish_correction_app/features/corrections/domain/error_category.dart';
import 'package:spanish_correction_app/features/history/domain/correction_submission.dart';
import 'package:spanish_correction_app/features/saved/domain/saved_correction.dart';
import 'package:spanish_correction_app/features/saved/domain/saved_explanation.dart';

void main() {
  late Directory tempDirectory;
  late FileCorrectionRepository repository;

  setUp(() async {
    tempDirectory = await Directory.systemTemp.createTemp(
      'spanish_correction_repository_test_',
    );
    repository = FileCorrectionRepository(
      file: File('${tempDirectory.path}/store.json'),
    );
  });

  tearDown(() async {
    if (await tempDirectory.exists()) {
      await tempDirectory.delete(recursive: true);
    }
  });

  test('keeps the 20 most recent submissions', () async {
    for (var index = 0; index < 22; index += 1) {
      await repository.addSubmission(_submission(index));
    }

    final submissions = await repository.getRecentSubmissions();

    expect(submissions, hasLength(20));
    expect(submissions.first.id, 'submission-21');
    expect(submissions.last.id, 'submission-2');
  });

  group('History trimming (decision D1, build step 4.4)', () {
    File storeFile() => File('${tempDirectory.path}/store.json');

    /// Fills History with cards 0 to 19, card 0 the oldest.
    Future<void> fill(
      FileCorrectionRepository repository, {
      Map<int, String> chats = const {},
    }) async {
      for (var index = 0; index < 20; index += 1) {
        await repository.addSubmission(
          _submission(index, chatId: chats[index]),
        );
      }
    }

    Future<List<String>> ids(FileCorrectionRepository repository) async => [
      for (final card in await repository.getRecentSubmissions()) card.id,
    ];

    test('History keeps 20 cards, and the 20th is added with nothing '
        'removed', () async {
      await fill(repository);

      expect(FileCorrectionRepository.historyLimit, 20);
      expect(await ids(repository), hasLength(20));
      expect((await ids(repository)).last, 'submission-0');
    });

    test('with nothing saved, a 21st card removes the oldest card', () async {
      await fill(repository);
      await repository.addSubmission(_submission(20));

      final cards = await ids(repository);
      expect(cards, hasLength(20));
      expect(cards.first, 'submission-20');
      expect(cards.last, 'submission-1');
      expect(cards, isNot(contains('submission-0')));
    });

    test('a 21st card removes the oldest card with a saved point, not the '
        'oldest card', () async {
      await fill(repository);
      // Points saved from cards 3 and 7. Card 3 is the older of the two.
      await repository.addSavedCorrection(_savedFrom(7));
      await repository.addSavedCorrection(_savedFrom(3));

      await repository.addSubmission(_submission(20));

      final cards = await ids(repository);
      expect(cards, hasLength(20));
      expect(cards, isNot(contains('submission-3')));
      expect(cards, contains('submission-0'));
      expect(cards, contains('submission-7'));

      // The next new card takes the other card with a saved point.
      await repository.addSubmission(_submission(21));
      final next = await ids(repository);
      expect(next, hasLength(20));
      expect(next, isNot(contains('submission-7')));
      expect(next, contains('submission-0'));

      // With no saved card left, the oldest card goes, as before.
      await repository.addSubmission(_submission(22));
      final last = await ids(repository);
      expect(last, hasLength(20));
      expect(last, isNot(contains('submission-0')));
      expect(last.last, 'submission-1');
    });

    test('Saved is not touched when a card is removed', () async {
      await fill(repository);
      await repository.addSavedCorrection(_savedFrom(3));
      final before = [
        for (final point in await repository.getSavedCorrections())
          point.toJson(),
      ];

      await repository.addSubmission(_submission(20));

      expect(await ids(repository), isNot(contains('submission-3')));
      final after = [
        for (final point in await repository.getSavedCorrections())
          point.toJson(),
      ];
      expect(after, before);
    });

    test('a saved point counts only for the card it came from: the same '
        'words in another checked text, or in another language, do not '
        'count', () async {
      await fill(repository);
      // Same phrase and suggestion as every card, but a different text.
      await repository.addSavedCorrection(
        _savedFrom(3, originalSentence: 'Ayer yo fue a la playa.'),
      );
      // The right text, but saved in Portuguese.
      await repository.addSavedCorrection(
        _savedFrom(5, id: 'saved-pt', language: Language.portuguese),
      );
      // The right text, but a point the card does not hold.
      await repository.addSavedCorrection(
        _savedFrom(6, id: 'saved-other', originalPhrase: 'Ayer'),
      );

      await repository.addSubmission(_submission(20));

      final cards = await ids(repository);
      expect(cards, isNot(contains('submission-0')));
      expect(cards, containsAll(['submission-3', 'submission-5']));
      expect(cards, contains('submission-6'));
    });

    test('a point removed from Saved no longer marks its card', () async {
      await fill(repository);
      await repository.addSavedCorrection(_savedFrom(3));
      await repository.removeSavedCorrection('saved-3');

      await repository.addSubmission(_submission(20));

      final cards = await ids(repository);
      expect(cards, contains('submission-3'));
      expect(cards, isNot(contains('submission-0')));
    });

    test('the card of a chat still on Home is never removed, saved point '
        'or not', () async {
      final repository = FileCorrectionRepository(
        file: storeFile(),
        chatIdsOnHome: () async => {'chat-a', 'chat-b'},
      );
      // Card 0, the oldest, belongs to a chat on Home. So does card 2,
      // which also has a saved point.
      await fill(repository, chats: {0: 'chat-a', 2: 'chat-b'});
      await repository.addSavedCorrection(_savedFrom(2));

      await repository.addSubmission(_submission(20));
      // No other card has a saved point, so the oldest that may go is 1.
      var cards = await ids(repository);
      expect(cards, hasLength(20));
      expect(cards, containsAll(['submission-0', 'submission-2']));
      expect(cards, isNot(contains('submission-1')));

      await repository.addSavedCorrection(_savedFrom(9));
      await repository.addSubmission(_submission(21));
      cards = await ids(repository);
      expect(cards, hasLength(20));
      expect(cards, containsAll(['submission-0', 'submission-2']));
      expect(cards, isNot(contains('submission-9')));
    });

    test('the card of a chat that has left Home is removed like any '
        'other', () async {
      final onHome = {'chat-a'};
      final repository = FileCorrectionRepository(
        file: storeFile(),
        chatIdsOnHome: () async => onHome,
      );
      await fill(repository, chats: {0: 'chat-a'});

      await repository.addSubmission(_submission(20));
      expect(await ids(repository), contains('submission-0'));

      // The chat is deleted from Home; its card is now the oldest card.
      onHome.clear();
      await repository.addSubmission(_submission(21));
      final cards = await ids(repository);
      expect(cards, hasLength(20));
      expect(cards, isNot(contains('submission-0')));
    });

    test(
      'if the chats on Home cannot be read, no chat card is removed',
      () async {
        final repository = FileCorrectionRepository(
          file: storeFile(),
          chatIdsOnHome: () async =>
              throw const FileSystemException('unreadable'),
        );
        await fill(repository, chats: {0: 'chat-a'});

        await repository.addSubmission(_submission(20));

        final cards = await ids(repository);
        expect(cards, hasLength(20));
        expect(cards, contains('submission-0'));
        expect(cards, isNot(contains('submission-1')));
      },
    );

    test('adding a card that is already in History replaces it and '
        'removes nothing', () async {
      await fill(repository);
      await repository.addSavedCorrection(_savedFrom(3));

      // Card 5 again, as when a chat's card gains a new sitting.
      await repository.addSubmission(_submission(5));

      final cards = await ids(repository);
      expect(cards, hasLength(20));
      expect(cards.first, 'submission-5');
      expect(cards, containsAll(['submission-0', 'submission-3']));
    });

    test('the card being added is never the one removed, even when its '
        'own point is already saved', () async {
      await fill(repository);
      await repository.addSavedCorrection(_savedFrom(20));

      await repository.addSubmission(_submission(20));

      final cards = await ids(repository);
      expect(cards.first, 'submission-20');
      expect(cards, isNot(contains('submission-0')));
    });

    test('a card remembers its chat when it is written and read '
        'back', () async {
      await repository.addSubmission(_submission(1, chatId: 'chat-a'));
      await repository.addSubmission(_submission(2));

      final cards = await FileCorrectionRepository(
        file: storeFile(),
      ).getRecentSubmissions();
      expect(cards.map((card) => card.chatId), [null, 'chat-a']);

      final written =
          jsonDecode(await storeFile().readAsString()) as Map<String, Object?>;
      final rows = (written['recent_submissions']! as List)
          .cast<Map<String, Object?>>();
      expect(rows.first.containsKey('chat_id'), isFalse);
      expect(rows.last['chat_id'], 'chat-a');
    });
  });

  group('one-time rename of the categories (build step 2.2)', () {
    Map<String, Object?> savedJson(String id, String category) => {
      'id': id,
      'category': category,
      'short_explanation': 'reason',
      'original_sentence': 'Hice una decisión.',
      'saved_at': '2026-11-01T10:00:00.000',
      'corrected_phrase': 'tomé',
      'original_phrase': 'hice',
      'corrected_sentence': 'Tomé una decisión.',
      'prompt_phrase': 'I made a decision.',
      'language': 'spanish',
    };

    Map<String, Object?> submissionJson(String category) => {
      'id': 'submission-old',
      'language': 'spanish',
      'created_at': '2026-11-01T10:00:00.000',
      'response': {
        'original_text': 'Hice una decisión.',
        'corrected_text': 'Tomé una decisión.',
        'corrections': [
          {
            'original_phrase': 'Hice',
            'start_index': 0,
            'end_index': 4,
            'corrected_phrase': 'Tomé',
            'category': category,
            'short_explanation': 'reason',
          },
        ],
      },
    };

    test(
      'renames old saved and History items and rewrites the file once',
      () async {
        final file = File('${tempDirectory.path}/store.json');
        await file.writeAsString(
          jsonEncode({
            'recent_submissions': [submissionJson('Word Choice')],
            'saved_corrections': [
              savedJson('a', 'Word Choice'),
              savedJson('b', 'Natural Language'),
              savedJson('c', 'Other'),
              savedJson('d', 'Grammar'),
            ],
            'walkthrough_activities': [],
          }),
        );

        final saved = await repository.getSavedCorrections();
        expect(saved.map((c) => c.category), [
          ErrorCategory.wordChoice,
          ErrorCategory.naturalPhrasing,
          ErrorCategory.naturalPhrasing,
          ErrorCategory.grammar,
        ]);

        // Reading was enough: the file itself now holds only the new names.
        final content = await file.readAsString();
        expect(content, isNot(contains('Natural Language')));
        expect(content, isNot(contains('"Other"')));
        expect(content, contains('"Word Choice"'));
        expect(content, contains('"Natural phrasing"'));

        final history = await repository.getRecentSubmissions();
        expect(
          history.single.response.corrections.single.category,
          ErrorCategory.wordChoice,
        );
        expect(saved.map((c) => c.id), ['a', 'b', 'c', 'd']);
      },
    );

    test('leaves a file with only new names untouched', () async {
      final file = File('${tempDirectory.path}/store.json');
      final original = jsonEncode({
        'recent_submissions': [],
        'saved_corrections': [savedJson('a', 'Word Choice')],
        'walkthrough_activities': [],
      });
      await file.writeAsString(original);

      await repository.getSavedCorrections();

      expect(await file.readAsString(), original);
    });
  });

  test('persists saved corrections', () async {
    final savedCorrection = SavedCorrection(
      id: 'saved-1',
      category: ErrorCategory.grammar,
      shortExplanation: 'Use fui for first-person preterite of ir.',
      originalSentence: 'Ayer yo fue al mercado.',
      explanation: const SavedExplanation(
        whyItsWrong: 'The verb ir uses fui for yo in the preterite.',
        inContext: 'Ayer fui al mercado.',
        alternatives: ['Fui al mercado ayer.'],
      ),
      savedAt: DateTime(2026, 5, 24),
      correctedPhrase: 'fui',
      originalPhrase: 'fue',
      correctedSentence: 'Ayer fui al mercado.',
      promptPhrase: 'Yesterday I went to the market.',
      language: Language.spanish,
    );

    await repository.addSavedCorrection(savedCorrection);

    final savedCorrections = await repository.getSavedCorrections();

    expect(savedCorrections, hasLength(1));
    expect(savedCorrections.single.id, 'saved-1');
    expect(savedCorrections.single.category, ErrorCategory.grammar);
  });

  test(
    'skips a malformed walkthrough activity without dropping other records',
    () async {
      Map<String, Object?> activityJson({
        required String sourcePhraseId,
        required String language,
      }) => {
        'source_phrase_id': sourcePhraseId,
        'target_sentence': 'voy a la tienda',
        'language': language,
        'questions': [
          {
            'english_stem': 'I am going',
            'correct_translation': 'voy',
            'distractors': ['va', 'vamos'],
            'chunk_position': 0,
          },
        ],
        'answers': <Object?>[null],
        'completed_at': null,
      };

      // One valid activity, one map-shaped but invalid activity (unrecognised
      // language -> WalkthroughActivity.fromJson throws), alongside valid
      // entries of every other record type, all in a single store file. Also
      // includes a leftover 'queued_submissions' key, hand-written rather
      // than built from the (now-removed) QueuedSubmission class — this is
      // what an existing install's store file looks like from before the
      // queued-submission feature was removed, confirming reading such a
      // file is still safe (no migration needed; the key is simply ignored).
      final storeJson = {
        'recent_submissions': [_submission(0).toJson()],
        'saved_corrections': [_savedCorrection().toJson()],
        'queued_submissions': [
          {
            'id': 'queued-1',
            'text': 'Ayer yo fue al mercado.',
            'created_at': DateTime(2026, 5, 24, 10).toIso8601String(),
            'language': 'spanish',
          },
        ],
        'walkthrough_activities': [
          activityJson(sourcePhraseId: 'phrase-1', language: 'spanish'),
          activityJson(sourcePhraseId: 'phrase-2', language: 'klingon'),
        ],
      };

      await File(
        '${tempDirectory.path}/store.json',
      ).writeAsString(jsonEncode(storeJson));

      final activities = await repository.getWalkthroughActivities();

      // The malformed activity is skipped; the valid one still loads.
      expect(activities, hasLength(1));
      expect(activities.single.sourcePhraseId, 'phrase-1');

      // Every other record type is unaffected by the corrupt walkthrough
      // entry, or by the leftover queued_submissions key.
      expect(await repository.getRecentSubmissions(), hasLength(1));
      expect(await repository.getSavedCorrections(), hasLength(1));
    },
  );

  test('a leftover queued_submissions key from before the queueing feature was '
      'removed is dropped from the store file on the next write, with no '
      'explicit migration step', () async {
    final storeFile = File('${tempDirectory.path}/store.json');
    await storeFile.writeAsString(
      jsonEncode({
        'recent_submissions': <Object?>[],
        'saved_corrections': <Object?>[],
        'queued_submissions': [
          {
            'id': 'queued-1',
            'text': 'Ayer yo fue al mercado.',
            'created_at': DateTime(2026, 5, 24, 10).toIso8601String(),
            'language': 'spanish',
          },
        ],
        'walkthrough_activities': <Object?>[],
      }),
    );

    // Any write at all rewrites the whole store — here, adding a new
    // submission.
    await repository.addSubmission(_submission(0));

    final rewritten =
        jsonDecode(await storeFile.readAsString()) as Map<String, Object?>;
    expect(rewritten.containsKey('queued_submissions'), isFalse);
    expect(rewritten['recent_submissions'], hasLength(1));
  });
}

SavedCorrection _savedCorrection() {
  return SavedCorrection(
    id: 'saved-1',
    category: ErrorCategory.grammar,
    shortExplanation: 'Use fui for first-person preterite of ir.',
    originalSentence: 'Ayer yo fue al mercado.',
    explanation: const SavedExplanation(
      whyItsWrong: 'The verb ir uses fui for yo in the preterite.',
      inContext: 'Ayer fui al mercado.',
      alternatives: ['Fui al mercado ayer.'],
    ),
    savedAt: DateTime(2026, 5, 24),
    correctedPhrase: 'fui',
    originalPhrase: 'fue',
    correctedSentence: 'Ayer fui al mercado.',
    promptPhrase: 'Yesterday I went to the market.',
    language: Language.spanish,
  );
}

/// A point saved from the card [_submission] makes for [index]. The
/// overrides make a saved point that does not belong to that card.
SavedCorrection _savedFrom(
  int index, {
  String? id,
  String? originalSentence,
  String originalPhrase = 'fue',
  Language language = Language.spanish,
}) {
  return SavedCorrection(
    id: id ?? 'saved-$index',
    category: ErrorCategory.grammar,
    shortExplanation: 'Use fui with yo in the preterite.',
    originalSentence: originalSentence ?? 'Ayer yo fue al mercado. $index',
    explanation: const SavedExplanation(
      whyItsWrong: 'The verb ir uses fui for yo in the preterite.',
      inContext: 'Ayer fui al mercado.',
      alternatives: [],
    ),
    savedAt: DateTime(2026, 11, 30),
    correctedPhrase: 'fui',
    originalPhrase: originalPhrase,
    correctedSentence: 'Ayer fui al mercado. $index',
    promptPhrase: 'Yesterday I went to the market.',
    language: language,
  );
}

CorrectionSubmission _submission(int index, {String? chatId}) {
  return CorrectionSubmission(
    id: 'submission-$index',
    chatId: chatId,
    createdAt: DateTime(2026, 5, 24, 12, index),
    language: Language.spanish,
    response: CorrectionResponse(
      originalText: 'Ayer yo fue al mercado. $index',
      correctedText: 'Ayer fui al mercado. $index',
      corrections: const [
        CorrectionItem(
          originalPhrase: 'fue',
          correctedPhrase: 'fui',
          category: ErrorCategory.grammar,
          shortExplanation: 'Use fui with yo in the preterite.',
        ),
      ],
    ),
  );
}
