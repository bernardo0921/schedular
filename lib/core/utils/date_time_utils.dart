/// Pure date and duration formatting utilities.
abstract final class DateTimeUtils {
  static const List<String> _monthAbbreviations = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  /// Returns midnight (`00:00:00.000`) for [date] in its local/UTC kind.
  static DateTime startOfDay(DateTime date) {
    return DateTime(date.year, date.month, date.day);
  }

  /// Returns the final millisecond (`23:59:59.999`) of [date].
  static DateTime endOfDay(DateTime date) {
    return DateTime(date.year, date.month, date.day, 23, 59, 59, 999);
  }

  /// Returns whether [a] and [b] fall on the same calendar date.
  static bool isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  /// Formats [duration] as compact hours and minutes (e.g. `1h 25m`, `45m`).
  static String formatDurationShort(Duration duration) {
    final safeSeconds = duration.inSeconds < 0 ? 0 : duration.inSeconds;
    final totalMinutes = safeSeconds ~/ 60;
    final hours = totalMinutes ~/ 60;
    final minutes = totalMinutes % 60;

    if (hours > 0 && minutes > 0) return '${hours}h ${minutes}m';
    if (hours > 0) return '${hours}h';
    return '${minutes}m';
  }

  /// Formats [duration] as a zero-padded clock string (`HH:MM:SS`, e.g. `00:42:15`).
  static String formatDurationClock(Duration duration) {
    final safeSeconds = duration.inSeconds < 0 ? 0 : duration.inSeconds;
    final hours = (safeSeconds ~/ 3600).toString().padLeft(2, '0');
    final minutes = ((safeSeconds % 3600) ~/ 60).toString().padLeft(2, '0');
    final seconds = (safeSeconds % 60).toString().padLeft(2, '0');
    return '$hours:$minutes:$seconds';
  }

  /// Returns `Today`, `Tomorrow`, `Overdue`, or a short month-day label (e.g. `Dec 4`).
  static String relativeDateLabel(DateTime date, {DateTime? reference}) {
    final now = reference ?? DateTime.now();
    final today = startOfDay(now);
    final target = startOfDay(date);

    if (target.isBefore(today)) return 'Overdue';
    if (target == today) return 'Today';
    if (target == today.add(const Duration(days: 1))) return 'Tomorrow';

    final month = _monthAbbreviations[date.month - 1];
    if (date.year != now.year) {
      return '$month ${date.day}, ${date.year}';
    }
    return '$month ${date.day}';
  }
}
