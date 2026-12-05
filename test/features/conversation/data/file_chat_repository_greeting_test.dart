import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:spanish_correction_app/core/enums/language.dart';
import 'package:spanish_correction_app/features/conversation/data/file_chat_repository.dart';
import 'package:spanish_correction_app/features/conversation/domain/chat.dart';

/// Build step 5.3: the waiting greeting is kept apart from the chats.
void main() {
  late Directory tempDirectory;
  late File file;
  late FileChatRepository repository;

  final at = DateTime(2026, 12, 5, 18, 5);

  Chat greeting() => Chat.greeting(
    id: 'greeting-1',
    language: Language.spanish,
    kind: ChatKind.followUp,
    opener: '¿Qué tal Toledo?',
    now: at,
  );

  setUp(() async {
    tempDirectory = await Directory.systemTemp.createTemp('greeting_store_');
    file = File('${tempDirectory.path}/${FileChatRepository.fileName}');
    repository = FileChatRepository(file: file, now: () => at);
  });

  tearDown(() async {
    if (await tempDirectory.exists()) {
      await tempDirectory.delete(recursive: true);
    }
  });

  test('nothing waits and nothing has been dealt with to start', () async {
    expect(await repository.getWaitingGreeting(), isNull);
    expect(await repository.getGreetingsHandledUntil(), isNull);
  });

  test('the waiting greeting and the time are kept in the file and read '
      'back by a new store', () async {
    await repository.setWaitingGreeting(greeting());
    await repository.setGreetingsHandledUntil(at);

    final again = FileChatRepository(file: file);
    final read = await again.getWaitingGreeting();
    expect(read?.id, 'greeting-1');
    expect(read?.kind, ChatKind.followUp);
    expect(read?.startedBy, ChatStarter.partner);
    expect(read?.turns.single.text, '¿Qué tal Toledo?');
    expect(await again.getGreetingsHandledUntil(), at);
    // Not one of the chats.
    expect(await again.getChats(), isEmpty);

    final json = jsonDecode(await file.readAsString()) as Map<String, Object?>;
    expect(json['waitingGreeting'], isA<Map<String, Object?>>());
    expect(json['greetingsHandledUntil'], at.toIso8601String());
  });

  test('saving the greeting unanswered stores nothing', () async {
    await repository.setWaitingGreeting(greeting());
    final result = await repository.saveChat(greeting());
    expect(result.stored, isFalse);
    expect(await repository.getWaitingGreeting(), isNotNull);
  });

  test('once answered it is stored as a chat and stops waiting', () async {
    await repository.setWaitingGreeting(greeting());
    final answered = greeting().withTurn(
      ChatTurn.learner(text: 'Muy bien', sentAt: at),
    );
    await repository.saveChat(answered);

    expect(await repository.getWaitingGreeting(), isNull);
    final chats = await repository.getChats();
    expect(chats.single.id, 'greeting-1');
    expect(chats.single.kind, ChatKind.followUp);
  });

  test('saving another chat leaves the greeting waiting', () async {
    await repository.setWaitingGreeting(greeting());
    await repository.saveChat(
      Chat(
        id: 'other',
        language: Language.spanish,
        createdAt: at,
      ).withTurn(ChatTurn.learner(text: 'Hola', sentAt: at)),
    );
    expect((await repository.getWaitingGreeting())?.id, 'greeting-1');
  });

  test('the greeting can be cleared', () async {
    await repository.setWaitingGreeting(greeting());
    await repository.setWaitingGreeting(null);
    expect(await repository.getWaitingGreeting(), isNull);
  });
}
