import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:schedule/core/utils/date_time_utils.dart';
import 'package:schedule/features/schedule/presentation/providers/schedule_providers.dart';

/// Horizontal scrollable week strip with week navigation, "Today" jump, and dot indicators.
class DayStripCalendar extends ConsumerStatefulWidget {
  const DayStripCalendar({super.key});

  @override
  ConsumerState<DayStripCalendar> createState() => _DayStripCalendarState();
}

class _DayStripCalendarState extends ConsumerState<DayStripCalendar> {
  static const int _initialPage = 5000;

  static const List<String> _weekdayLabels = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  static const List<String> _monthNames = [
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

  late final DateTime _anchorWeekStart;
  late final PageController _pageController;
  late int _currentPage;

  @override
  void initState() {
    super.initState();
    final initialSelected = ref.read(selectedScheduleDateProvider);
    _anchorWeekStart = _startOfWeek(initialSelected);
    _currentPage = _initialPage;
    _pageController = PageController(initialPage: _initialPage);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  static DateTime _startOfWeek(DateTime date) {
    final normalized = DateTimeUtils.startOfDay(date);
    return DateTime(
      normalized.year,
      normalized.month,
      normalized.day - (normalized.weekday - 1),
    );
  }

  DateTime _weekStartForPage(int page) {
    final weekOffset = page - _initialPage;
    return DateTime(
      _anchorWeekStart.year,
      _anchorWeekStart.month,
      _anchorWeekStart.day + (weekOffset * 7),
    );
  }

  int _pageForDate(DateTime date) {
    final targetWeekStart = _startOfWeek(date);
    final diffDays = targetWeekStart.difference(_anchorWeekStart).inDays;
    final weekOffset = (diffDays / 7).round();
    return _initialPage + weekOffset;
  }

  void _shiftWeek(int deltaWeeks) {
    final targetPage = _currentPage + deltaWeeks;
    if (_pageController.hasClients) {
      _pageController.animateToPage(
        targetPage,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    }
  }

  String _headerLabel(DateTime weekStart, DateTime selectedDate) {
    final weekEnd = DateTime(weekStart.year, weekStart.month, weekStart.day + 6);
    final reference =
        !selectedDate.isBefore(weekStart) && !selectedDate.isAfter(weekEnd)
            ? selectedDate
            : DateTime(weekStart.year, weekStart.month, weekStart.day + 3);
    return '${_monthNames[reference.month - 1]} ${reference.year}';
  }

  @override
  Widget build(BuildContext context) {
    final selectedDate = ref.watch(selectedScheduleDateProvider);
    final today = DateTimeUtils.startOfDay(DateTime.now());
    final displayedWeekStart = _weekStartForPage(_currentPage);

    ref.listen<DateTime>(selectedScheduleDateProvider, (previous, next) {
      final targetPage = _pageForDate(next);
      if (targetPage != _currentPage && _pageController.hasClients) {
        _pageController.animateToPage(
          targetPage,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        );
      }
    });

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      color: colorScheme.surface,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  _headerLabel(displayedWeekStart, selectedDate),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              TextButton(
                onPressed: () =>
                    ref.read(selectedScheduleDateProvider.notifier).goToToday(),
                child: const Text('Today'),
              ),
              IconButton(
                icon: const Icon(Icons.chevron_left),
                tooltip: 'Previous week',
                onPressed: () => _shiftWeek(-1),
              ),
              IconButton(
                icon: const Icon(Icons.chevron_right),
                tooltip: 'Next week',
                onPressed: () => _shiftWeek(1),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 72,
            child: PageView.builder(
              controller: _pageController,
              onPageChanged: (page) {
                setState(() => _currentPage = page);
              },
              itemBuilder: (context, page) {
                final weekStart = _weekStartForPage(page);
                return _WeekRow(
                  weekStart: weekStart,
                  selectedDate: selectedDate,
                  today: today,
                  weekdayLabels: _weekdayLabels,
                  onSelectDay: (day) {
                    ref
                        .read(selectedScheduleDateProvider.notifier)
                        .selectDate(day);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _WeekRow extends ConsumerWidget {
  const _WeekRow({
    required this.weekStart,
    required this.selectedDate,
    required this.today,
    required this.weekdayLabels,
    required this.onSelectDay,
  });

  final DateTime weekStart;
  final DateTime selectedDate;
  final DateTime today;
  final List<String> weekdayLabels;
  final ValueChanged<DateTime> onSelectDay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final indicatorsAsync = ref.watch(weekScheduleIndicatorsProvider(weekStart));
    final indicators = indicatorsAsync.value ?? const {};
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Row(
      children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Builder(
              builder: (context) {
                final day = DateTime(
                  weekStart.year,
                  weekStart.month,
                  weekStart.day + i,
                );
                final isSelected = DateTimeUtils.isSameDay(day, selectedDate);
                final isToday = DateTimeUtils.isSameDay(day, today);
                final indicator = indicators[day];

                final backgroundColor = isSelected
                    ? colorScheme.primary
                    : Colors.transparent;
                final textColor = isSelected
                    ? colorScheme.onPrimary
                    : isToday
                        ? colorScheme.primary
                        : colorScheme.onSurface;
                final weekdayColor = isSelected
                    ? colorScheme.onPrimary.withValues(alpha: 0.85)
                    : colorScheme.onSurfaceVariant;

                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: InkWell(
                    key: ValueKey('day_pill_${day.year}_${day.month}_${day.day}'),
                    onTap: () => onSelectDay(day),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      decoration: BoxDecoration(
                        color: backgroundColor,
                        borderRadius: BorderRadius.circular(12),
                        border: !isSelected && isToday
                            ? Border.all(color: colorScheme.primary, width: 1.5)
                            : null,
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            weekdayLabels[i],
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: weekdayColor,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${day.day}',
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: textColor,
                              fontWeight: isSelected || isToday
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 4),
                          SizedBox(
                            height: 6,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                if (indicator?.hasTasks ?? false)
                                  Container(
                                    width: 5,
                                    height: 5,
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? colorScheme.onPrimary
                                          : colorScheme.error,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                if ((indicator?.hasTasks ?? false) &&
                                    (indicator?.hasActivities ?? false))
                                  const SizedBox(width: 3),
                                if (indicator?.hasActivities ?? false)
                                  Container(
                                    width: 5,
                                    height: 5,
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? colorScheme.onPrimary
                                          : colorScheme.primary,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}
