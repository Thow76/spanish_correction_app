// Build step L.1: the fourth place in the bar, Learn, opens on the games
// for Spanish, and Portuguese keeps its own Learn page. Offline.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spanish_correction_app/core/enums/language.dart';
import 'package:spanish_correction_app/core/services/walkthrough_service.dart';
import 'package:spanish_correction_app/features/corrections/application/correction_repository_controller.dart';
import 'package:spanish_correction_app/features/corrections/application/correction_service.dart';
import 'package:spanish_correction_app/features/learn/presentation/learn_screen.dart';
import 'package:spanish_correction_app/features/learn/presentation/portuguese_learn_screen.dart';
import 'package:spanish_correction_app/features/navigation/application/new_items_marker.dart';
import 'package:spanish_correction_app/features/navigation/presentation/app_shell.dart';
import 'package:spanish_correction_app/features/write/application/transcription_service.dart';

import '../introduction/fake_profile_repository.dart';
import 'in_memory_correction_repository.dart';

class _UnusedCorrectionService implements CorrectionService {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _UnusedTranscriptionService implements TranscriptionService {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  Future<void> openLearn(WidgetTester tester, Language language) async {
    SharedPreferences.setMockInitialValues({});
    final controller = CorrectionRepositoryController(
      InMemoryCorrectionRepository(),
    );
    final marker = NewItemsMarker(repositoryController: controller);
    await tester.runAsync(marker.load);
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: AppShell(
          correctionService: _UnusedCorrectionService(),
          repositoryController: controller,
          transcriptionService: _UnusedTranscriptionService(),
          walkthroughService: WalkthroughService(apiKey: '', model: 'test'),
          newItemsMarker: marker,
          profileRepository: FakeProfileRepository(),
          language: language,
          onChangeLanguage: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Learn'));
    await tester.pumpAndSettle();
  }

  testWidgets('for Spanish, Learn opens on the games, without Traducir '
      'frases', (tester) async {
    await openLearn(tester, Language.spanish);
    expect(find.byType(LearnScreen), findsOneWidget);
    expect(find.byIcon(Icons.school), findsOneWidget);
    expect(find.text('Aprender'), findsOneWidget);
    expect(find.text('Traducir frases'), findsNothing);
    expect(find.byKey(const ValueKey('learn-no-mistakes')), findsOneWidget);
  });

  testWidgets('for Portuguese, Learn keeps its page and Traduzir frases', (
    tester,
  ) async {
    await openLearn(tester, Language.portuguese);
    expect(find.byType(PortugueseLearnScreen), findsOneWidget);
    expect(find.byType(LearnScreen), findsNothing);
    expect(find.text('Traduzir frases'), findsOneWidget);
  });
}
