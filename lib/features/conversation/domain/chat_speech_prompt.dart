import '../../../core/enums/language.dart';

/// The guidance sent with the learner's speech to both of the chat
/// microphone's models (decision B3a; build step 3.4b).
///
/// It asks for three things. First, only the learner's own voice: a
/// television, a radio or other people talking in the room, in any
/// language, are to be left out. Second, the words exactly as spoken: the
/// app exists to give feedback on the learner's Spanish, so the service
/// must not tidy their mistakes away. Third, English is kept only where a
/// learner really uses it (Andrew, 30 Nov 2026): a name or title that is
/// in English, such as a film, and a word they are asking about, as in
/// "¿Cómo se dice ... en español?" or "No sé cómo se dice ...". Any other
/// English is taken to be the background. An earlier wording told the
/// models to leave English out altogether, and "good" came back as the
/// German "gut".
///
/// This is guidance, not a switch: the models follow it most of the time,
/// not always. The request also names the language, and the phone's own
/// noise suppression is on.
String chatSpeechPrompt(Language language) {
  final spanish = language != Language.portuguese;
  final name = spanish ? 'Spanish' : 'Portuguese';
  final asking = spanish
      ? '"¿Cómo se dice ... en español?" or "No sé cómo se dice ..."'
      : '"Como se diz ... em português?" or "Não sei como se diz ..."';
  return 'One person, a learner of $name, is speaking $name close to the '
      'microphone. Write down only what this person says. They use '
      'English in two cases only, and then it is written in English, '
      'exactly as said: a name or title that is in English, such as a '
      'film, a song, a book or a brand; and a word or phrase they are '
      'asking about, as in $asking. Any other English, and anything in '
      'another language, comes from the background and is left out. '
      'Never write a word in a language other than $name or English. '
      'Leave out everything from the background: television, radio, '
      'music and other people talking. If only background sound is '
      'heard, write nothing. Write the learner\'s words exactly as '
      'spoken, mistakes included; do not correct, improve or translate '
      'them.';
}
