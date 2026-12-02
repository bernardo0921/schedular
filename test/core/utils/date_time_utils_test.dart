import 'package:flutter_test/flutter_test.dart';
import 'package:schedule/core/utils/date_time_utils.dart';

void main() {
  group('DateTimeUtils', () {
    test('startOfDay and endOfDay return day boundaries', () {
      final sample = DateTime(2026, 12, 2, 14, 35, 10);

      expect(DateTimeUtils.startOfDay(sample), DateTime(2026, 12, 2));
      expect(
        DateTimeUtils.endOfDay(sample),
        DateTime(2026, 12, 2, 23, 59, 59, 999),
      );
    });

    test('formatDurationShort formats hours and minutes cleanly', () {
      expect(
        DateTimeUtils.formatDurationShort(const Duration(hours: 1, minutes: 25)),
        '1h 25m',
      );
      expect(
        DateTimeUtils.formatDurationShort(const Duration(hours: 2)),
        '2h',
      );
      expect(
        DateTimeUtils.formatDurationShort(const Duration(minutes: 42)),
        '42m',
      );
      expect(
        DateTimeUtils.formatDurationShort(const Duration(minutes: -5)),
        '0m',
      );
    });

    test('formatDurationClock formats HH:MM:SS', () {
      expect(
        DateTimeUtils.formatDurationClock(
          const Duration(minutes: 42, seconds: 15),
        ),
        '00:42:15',
      );
      expect(
        DateTimeUtils.formatDurationClock(
          const Duration(hours: 12, minutes: 3, seconds: 4),
        ),
        '12:03:04',
      );
    });

    test('relativeDateLabel returns Overdue, Today, Tomorrow, and dates', () {
      final ref = DateTime(2026, 12, 2, 10, 0);

      expect(
        DateTimeUtils.relativeDateLabel(DateTime(2026, 12, 1, 23), reference: ref),
        'Overdue',
      );
      expect(
        DateTimeUtils.relativeDateLabel(DateTime(2026, 12, 2, 18), reference: ref),
        'Today',
      );
      expect(
        DateTimeUtils.relativeDateLabel(DateTime(2026, 12, 3, 9), reference: ref),
        'Tomorrow',
      );
      expect(
        DateTimeUtils.relativeDateLabel(DateTime(2026, 12, 5, 9), reference: ref),
        'Dec 5',
      );
    });
  });
}
