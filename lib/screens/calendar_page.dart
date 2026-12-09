import 'package:flutter/material.dart';

import '../core/format.dart';
import '../models/cloud_models.dart';
import '../models/gala.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

/// A gala as the calendar sees it. [shared] is set for galas other people
/// shared with you.
class CalendarItem {
  const CalendarItem(this.gala, {this.shared});
  final Gala gala;
  final SharedGala? shared;
}

const _monthNames = [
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

const _weekdayInitials = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];

/// Month view of every gala. Days with galas get a dot, days inside a
/// multi-day outing are tinted, and tapping a day lists what's on.
class GalaCalendarPage extends StatefulWidget {
  const GalaCalendarPage({super.key, required this.items, required this.onOpen});
  final List<CalendarItem> items;
  final void Function(CalendarItem item) onOpen;

  @override
  State<GalaCalendarPage> createState() => _GalaCalendarPageState();
}

class _GalaCalendarPageState extends State<GalaCalendarPage> {
  late DateTime month;
  late DateTime selected;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    selected = DateTime(now.year, now.month, now.day);
    month = DateTime(now.year, now.month);
  }

  bool _onDay(CalendarItem item, DateTime day) =>
      !day.isBefore(item.gala.startDay) && !day.isAfter(item.gala.lastDay);

  List<CalendarItem> _itemsOn(DateTime day) =>
      widget.items.where((item) => _onDay(item, day)).toList()
        ..sort((a, b) => a.gala.date.compareTo(b.gala.date));

  void _goTo(DateTime target) {
    final now = DateTime.now();
    setState(() {
      month = DateTime(target.year, target.month);
      selected = (month.year == now.year && month.month == now.month)
          ? DateTime(now.year, now.month, now.day)
          : month;
    });
  }

  void _shift(int months) => _goTo(DateTime(month.year, month.month + months));

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final onSelected = _itemsOn(selected);
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragEnd: (details) {
        final v = details.primaryVelocity ?? 0;
        if (v < -300) _shift(1);
        if (v > 300) _shift(-1);
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 110),
        children: [
          _header(today),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
              child: Column(
                children: [
                  Row(
                    children: [
                      for (final initial in _weekdayInitials)
                        Expanded(
                          child: Center(
                            child: Text(
                              initial,
                              style: TextStyle(
                                color: context.muted,
                                fontWeight: FontWeight.w700,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ..._weeks(today),
                ],
              ),
            ),
          ),
          const SizedBox(height: 22),
          Text(
            longDate(selected),
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 18,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 12),
          if (onSelected.isEmpty)
            const MessageCard('No galas on this day.')
          else
            for (final item in onSelected) _tile(item),
        ],
      ),
    );
  }

  Widget _header(DateTime today) {
    final showingToday = month.year == today.year && month.month == today.month;
    return Row(
      children: [
        IconButton(
          tooltip: 'Previous month',
          onPressed: () => _shift(-1),
          icon: const Icon(Icons.chevron_left_rounded),
        ),
        Expanded(
          child: Text(
            '${_monthNames[month.month - 1]} ${month.year}',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 20,
              letterSpacing: -0.3,
            ),
          ),
        ),
        IconButton(
          tooltip: 'Next month',
          onPressed: () => _shift(1),
          icon: const Icon(Icons.chevron_right_rounded),
        ),
        TextButton(
          onPressed: showingToday && sameDay(selected, today)
              ? null
              : () => _goTo(today),
          child: const Text('Today'),
        ),
      ],
    );
  }

  /// The month as rows of seven days, Sunday first.
  List<Widget> _weeks(DateTime today) {
    final first = DateTime(month.year, month.month);
    final lead = first.weekday % 7; // Sunday -> 0
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final rows = ((lead + daysInMonth) / 7).ceil();
    return [
      for (var r = 0; r < rows; r++)
        Row(
          children: [
            for (var c = 0; c < 7; c++)
              Expanded(
                child: _cell(
                  r * 7 + c - lead + 1,
                  daysInMonth,
                  today,
                ),
              ),
          ],
        ),
    ];
  }

  Widget _cell(int dayNumber, int daysInMonth, DateTime today) {
    if (dayNumber < 1 || dayNumber > daysInMonth) {
      return const SizedBox(height: 52);
    }
    final day = DateTime(month.year, month.month, dayNumber);
    final here = _itemsOn(day);
    final isSelected = sameDay(day, selected);
    final isToday = sameDay(day, today);
    final inRange = here.any((item) => item.gala.isMultiDay);
    final fg = isSelected ? context.onBrand : null;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => setState(() => selected = day),
      child: Container(
        height: 52,
        margin: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: isSelected
              ? context.brandColor
              : (inRange ? context.soft : null),
          borderRadius: BorderRadius.circular(14),
          border: isToday && !isSelected
              ? Border.all(color: context.brandColor, width: 1.6)
              : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '$dayNumber',
              style: TextStyle(
                color: fg,
                fontWeight: isToday || isSelected
                    ? FontWeight.w800
                    : FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            SizedBox(
              height: 6,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final item in here.take(3))
                    Container(
                      width: 6,
                      height: 6,
                      margin: const EdgeInsets.symmetric(horizontal: 1.5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isSelected
                            ? context.onBrand
                            : item.gala.status == 'Cancelled'
                            ? context.muted
                            : context.brandColor,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tile(CalendarItem item) {
    final gala = item.gala;
    final places = gala.places;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        child: InkWell(
          onTap: () => widget.onOpen(item),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          statusPill(gala.status),
                          if (item.shared != null) pill('Shared with you'),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        gala.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 17,
                          height: 1.15,
                        ),
                      ),
                      infoRow(
                        Icons.calendar_month_outlined,
                        '${shortDateRange(gala.date, gala.endDate)} · ${whenLabel(gala.date, gala.endDate)}',
                      ),
                      infoRow(
                        Icons.location_on_outlined,
                        places.isEmpty
                            ? 'Location not set'
                            : places
                                  .map((place) => shortName(place.name))
                                  .join(' · '),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: context.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
