import 'package:flutter/material.dart';

import '../../../core/enums/language.dart';
import '../../../core/services/walkthrough_service.dart';
import '../../../shared/design/app_spacing.dart';
import '../../../shared/widgets/app_header.dart';
import '../../corrections/application/correction_repository_controller.dart';
import '../../corrections/application/correction_service.dart';
import '../../write/application/transcription_service.dart';
import 'game_session_builder_screen.dart';
import 'widgets/game_tile.dart';

/// The Learn page for Portuguese, as it was before the games came to Learn.
///
/// The games replace Learn for Spanish only (slice L, decisions G7 and
/// G9). Portuguese has no games yet and is left untouched, so it keeps
/// Traduzir frases and its two "coming soon" tiles.
class PortugueseLearnScreen extends StatelessWidget {
  const PortugueseLearnScreen({
    required this.repositoryController,
    required this.transcriptionService,
    required this.correctionService,
    required this.walkthroughService,
    super.key,
  });

  final CorrectionRepositoryController repositoryController;
  final TranscriptionService transcriptionService;
  final CorrectionService correctionService;
  final WalkthroughService walkthroughService;

  static const _soonLabel = 'Em breve';

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 390),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 48, 16, 24),
            children: [
              const AppHeader(title: 'Aprender'),
              const SizedBox(height: AppSpacing.xl),
              GameTile(
                title: 'Traduzir frases',
                description: 'Veja a frase em inglês e diga em português.',
                icon: Icons.translate,
                onTap: () => _openPromptedProductionGame(context),
              ),
              const SizedBox(height: AppSpacing.md),
              GameTile(
                title: 'Ordenar palavras',
                description: _soonLabel,
                icon: Icons.reorder,
                enabled: false,
                disabledLabel: _soonLabel,
                onTap: () {},
              ),
              const SizedBox(height: AppSpacing.md),
              GameTile(
                title: 'Cartões',
                description: _soonLabel,
                icon: Icons.style,
                enabled: false,
                disabledLabel: _soonLabel,
                onTap: () {},
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openPromptedProductionGame(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => GameSessionBuilderScreen(
          repositoryController: repositoryController,
          transcriptionService: transcriptionService,
          correctionService: correctionService,
          walkthroughService: walkthroughService,
          language: Language.portuguese,
        ),
      ),
    );
  }
}
