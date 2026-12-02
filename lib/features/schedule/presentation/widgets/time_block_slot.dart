import 'package:material_ui/material_ui.dart';
import 'package:schedule/core/database/app_database.dart';
import 'package:schedule/core/theme/app_theme.dart';
import 'package:schedule/core/utils/date_time_utils.dart';
import 'package:schedule/features/schedule/presentation/providers/schedule_providers.dart';

/// Renders a single planned or logged activity block on the daily timeline.
class TimeBlockSlot extends StatelessWidget {
  const TimeBlockSlot({
    super.key,
    required this.block,
    this.category,
    this.currentTime,
    this.onTap,
    this.onConfirmAndLog,
  });

  final TimelineBlock block;
  final Category? category;
  final DateTime? currentTime;
  final VoidCallback? onTap;
  final VoidCallback? onConfirmAndLog;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final activity = block.activity;
    final accentColor = AppTheme.categoryColor(category?.colorHex);
    final isPlanned = activity.isPlanned;
    final now = currentTime ?? DateTime.now();
    final endTime = activity.endTime;

    final isInProgress = isPlanned &&
        endTime != null &&
        !now.isBefore(activity.startTime) &&
        now.isBefore(endTime);
    final isPastPlanned =
        isPlanned && endTime != null && !now.isBefore(endTime);

    final startText = TimeOfDay.fromDateTime(activity.startTime).format(context);
    final endText =
        endTime != null ? TimeOfDay.fromDateTime(endTime).format(context) : 'Active';
    final duration = (endTime ?? now).difference(activity.startTime);
    final durationText = endTime != null
        ? DateTimeUtils.formatDurationShort(duration)
        : 'Running • ${DateTimeUtils.formatDurationShort(duration)}';

    final cardContent = InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 4,
              height: 44,
              decoration: BoxDecoration(
                color: accentColor,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          activity.title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _TypeBadge(
                        isPlanned: isPlanned,
                        isInProgress: isInProgress,
                        color: accentColor,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.schedule,
                            size: 14,
                            color: colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '$startText – $endText ($durationText)',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      if (category != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: accentColor.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            category!.name,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.brightness == Brightness.dark
                                  ? Colors.white
                                  : accentColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      if (block.hasOverlap)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: colorScheme.errorContainer,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.warning_amber_rounded,
                                size: 13,
                                color: colorScheme.onErrorContainer,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Overlap',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colorScheme.onErrorContainer,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  if (activity.notes != null &&
                      activity.notes!.trim().isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      activity.notes!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  if (isPastPlanned && onConfirmAndLog != null) ...[
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerRight,
                      child: FilledButton.tonalIcon(
                        onPressed: onConfirmAndLog,
                        icon: const Icon(Icons.check_circle_outline, size: 16),
                        label: const Text('Confirm & Log'),
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );

    if (isInProgress) {
      return Material(
        color: accentColor.withValues(alpha: 0.10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: block.hasOverlap ? colorScheme.error : accentColor,
            width: 2,
          ),
        ),
        child: cardContent,
      );
    }

    if (isPlanned) {
      return CustomPaint(
        painter: _DashedRoundedRectPainter(
          color: block.hasOverlap
              ? colorScheme.error
              : accentColor.withValues(alpha: 0.8),
          radius: 14,
          strokeWidth: 1.5,
        ),
        child: Material(
          color: colorScheme.surface,
          borderRadius: BorderRadius.circular(14),
          child: cardContent,
        ),
      );
    }

    return Material(
      color: accentColor.withValues(alpha: 0.14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: block.hasOverlap
              ? colorScheme.error
              : accentColor.withValues(alpha: 0.4),
          width: block.hasOverlap ? 1.5 : 1,
        ),
      ),
      child: cardContent,
    );
  }
}

class _TypeBadge extends StatelessWidget {
  const _TypeBadge({
    required this.isPlanned,
    required this.isInProgress,
    required this.color,
  });

  final bool isPlanned;
  final bool isInProgress;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = isInProgress
        ? 'In Progress'
        : isPlanned
            ? 'Planned'
            : 'Logged';
    final icon = isInProgress
        ? Icons.play_circle_outline
        : isPlanned
            ? Icons.event_available_outlined
            : Icons.check_circle_outline;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: isPlanned && !isInProgress
            ? Colors.transparent
            : color.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: color.withValues(alpha: isPlanned && !isInProgress ? 0.7 : 0.4),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 12,
            color: theme.brightness == Brightness.dark ? Colors.white : color,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.brightness == Brightness.dark ? Colors.white : color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _DashedRoundedRectPainter extends CustomPainter {
  const _DashedRoundedRectPainter({
    required this.color,
    required this.radius,
    required this.strokeWidth,
  });

  final Color color;
  final double radius;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;

    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    final path = Path()..addRRect(rrect);
    const dashWidth = 6.0;
    const dashGap = 4.0;

    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = (distance + dashWidth).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += dashWidth + dashGap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRoundedRectPainter oldDelegate) {
    return color != oldDelegate.color ||
        radius != oldDelegate.radius ||
        strokeWidth != oldDelegate.strokeWidth;
  }
}
