import '../../../core/enums/language.dart';

/// The guidance sent with the learner's speech to both of the chat
/// microphone's models (decision B3a; build step 3.4b).
///
/// It asks for two things. First, only the learner's own voice: a
/// television, a radio or other people talking in the room, in any
/// language, are to be left out. Second, the words exactly as spoken:
/// the app exists to give feedback on the learner's Spanish, so the
/// service must not tidy their mistakes away.
///
/// This is guidance, not a switch: the models follow it most of the time,
/// not always. The request also names the language, and the phone's own
/// noise suppression is on.
String chatSpeechPrompt(Language language) {
  final name = language == Language.portuguese ? 'Portuguese' : 'Spanish';
  return 'One person, a learner of $name, is speaking $name close to the '
      'microphone. Write down only what this person says, in $name. '
      'Leave out everything from the background: television, radio, music '
      'and other people talking, in any language, including English. If '
      'only background sound is heard, write nothing. Write the '
      'learner\'s words exactly as spoken, mistakes included; do not '
      'correct or improve them, and do not translate.';
}
