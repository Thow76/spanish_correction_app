/// Day markers in the chat view (decision B3, point 3; build step 3.4).
///
/// A chat picked up on a later day carries on with a marker between the
/// two days' messages. These are the plain rules for where a marker goes
/// and what it says.
library;

const _weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// Whether [a] and [b] fall on the same day, by the phone's own clock.
bool isSameDay(DateTime a, DateTime b) {
  final first = a.toLocal();
  final second = b.toLocal();
  return first.year == second.year &&
      first.month == second.month &&
      first.day == second.day;
}

/// Whether a day marker goes above a message sent at [sentAt], given when
/// the message before it was sent. The first message of a chat has none.
bool needsDayMarker({required DateTime? previous, required DateTime sentAt}) =>
    previous != null && !isSameDay(previous, sentAt);

/// What the marker says for a message sent on [day]: "Today", "Yesterday",
/// or the date in words ("Saturday 28 November"), with the year when it is
/// not this year.
String dayMarkerLabel(DateTime day, {required DateTime now}) {
  final date = day.toLocal();
  final today = now.toLocal();
  if (isSameDay(date, today)) {
    return 'Today';
  }
  final yesterday = DateTime(today.year, today.month, today.day - 1);
  if (isSameDay(date, yesterday)) {
    return 'Yesterday';
  }
  final words =
      '${_weekdays[date.weekday - 1]} ${date.day} ${_months[date.month - 1]}';
  return date.year == today.year ? words : '$words ${date.year}';
}
