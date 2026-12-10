import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/schedule.dart';
import '../models/location.dart';
import '../models/weather_info.dart';
import '../theme/app_theme.dart';

/// The shareable plan image: a poster-style ticket with a date block, a
/// timeline of stops, the people coming and the plan notes.
///
/// It is always drawn on a 360px-wide canvas and scaled to fit, so exports
/// look identical on every device. The height grows with the number of stops,
/// participants, tags and the length of the plan.
class PlanCard extends StatelessWidget {
  const PlanCard({
    super.key,
    required this.name,
    required this.date,
    this.endDate,
    required this.locations,
    required this.tags,
    required this.plan,
    this.weatherText = '',
    this.weatherCode = -1,
    this.guests = const [],
    this.background = 0,
    this.status = '',
  });
  final String name;
  final DateTime date;

  /// Last day of a multi-day outing, or null for a single day.
  final DateTime? endDate;
  final List<GalaLocation> locations;
  final List<String> tags;
  final String plan;
  final String weatherText;
  final int weatherCode;

  /// Names of the people who are coming.
  final List<String> guests;

  /// Background colour (ARGB). 0 means the default Outly green.
  final int background;

  /// Planning, Upcoming or Done. Left out of the image when empty.
  final String status;

  static const _canvasWidth = 360.0;
  static const _minHeight = 560.0;
  static const _padding = 26.0;
  static const _months = [
    'JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN',
    'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC',
  ];
  static const _weekdays = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth.isFinite
          ? constraints.maxWidth
          : _canvasWidth;
      // A tight width makes FittedBox scale the canvas up or down to fit,
      // and the height follows the content.
      return SizedBox(
        width: width,
        child: FittedBox(
          fit: BoxFit.fitWidth,
          alignment: Alignment.topCenter,
          child: SizedBox(width: _canvasWidth, child: canvas()),
        ),
      );
    },
  );

  Color get _deep => planGradient(background).first;

  Widget caption(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      children: [
        Text(
          text,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.w900,
            letterSpacing: 2,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(child: Container(height: 1, color: Colors.white24)),
      ],
    ),
  );

  Widget tagPill(String text) => DecoratedBox(
    decoration: BoxDecoration(
      border: Border.all(color: Colors.white54),
      borderRadius: BorderRadius.circular(30),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );

  /// White calendar tile: month on a coloured band, big day, weekday.
  Widget dateTile(bool multiDay) {
    final sameMonth =
        multiDay && endDate!.month == date.month && endDate!.year == date.year;
    final dayText = sameMonth ? '${date.day}–${endDate!.day}' : '${date.day}';
    return Container(
      width: 84,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(50),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: double.infinity,
            color: _deep,
            padding: const EdgeInsets.symmetric(vertical: 6),
            alignment: Alignment.center,
            child: Text(
              _months[date.month - 1],
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w900,
                letterSpacing: 2.4,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              dayText,
              style: TextStyle(
                color: _deep,
                fontSize: sameMonth ? 28 : 38,
                height: 1,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 10),
            child: Text(
              multiDay && !sameMonth
                  ? '→ ${_months[endDate!.month - 1]} ${endDate!.day}'
                  : _weekdays[date.weekday - 1],
              style: const TextStyle(
                color: Colors.black54,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget dayHeader(int day) {
    final when = DateTime(date.year, date.month, date.day + day);
    return Padding(
      padding: const EdgeInsets.only(left: 62, bottom: 10, top: 2),
      child: Text(
        'DAY ${day + 1} · ${_months[when.month - 1]} ${when.day}',
        style: const TextStyle(
          color: Colors.white70,
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.4,
        ),
      ),
    );
  }

  /// One stop on the timeline: time, numbered badge on a rail, place name.
  Widget stopRow(int index) {
    final stop = locations[index];
    final last = index == locations.length - 1;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 52,
            child: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                stop.time.isEmpty ? '' : timeLabel(stop.time),
                textAlign: TextAlign.right,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Column(
            children: [
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '${index + 1}',
                  style: TextStyle(
                    color: _deep,
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              if (!last)
                Expanded(child: Container(width: 2, color: Colors.white38)),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: 3, bottom: last ? 0 : 16),
              child: Text(
                shortName(stop.name),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  height: 1.2,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget timeline(bool multiDay) {
    final rows = <Widget>[];
    int? lastDay;
    for (var i = 0; i < locations.length; i++) {
      final day = stopDay(locations[i], date);
      if (multiDay && day != lastDay) {
        rows.add(dayHeader(day));
        lastDay = day;
      }
      rows.add(stopRow(i));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: rows);
  }

  Widget avatar(String label, {bool filled = true}) => Container(
    width: 36,
    height: 36,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: filled ? Colors.white : _deep,
      shape: BoxShape.circle,
      border: Border.all(color: _deep, width: 2.5),
    ),
    child: Text(
      label,
      style: TextStyle(
        color: filled ? _deep : Colors.white,
        fontSize: 14,
        fontWeight: FontWeight.w900,
      ),
    ),
  );

  Widget avatarStack(List<String> names) {
    const overlap = 24.0;
    final shown = names.take(7).toList();
    final extra = names.length - shown.length;
    final count = shown.length + (extra > 0 ? 1 : 0);
    return SizedBox(
      height: 36,
      width: 36 + (count - 1) * overlap,
      child: Stack(
        children: [
          for (var i = 0; i < shown.length; i++)
            Positioned(
              left: i * overlap,
              child: avatar(shown[i].trim()[0].toUpperCase()),
            ),
          if (extra > 0)
            Positioned(
              left: shown.length * overlap,
              child: avatar('+$extra', filled: false),
            ),
        ],
      ),
    );
  }

  Widget dashedLine() => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      for (var i = 0; i < 38; i++)
        Container(width: 4, height: 2, color: Colors.white38),
    ],
  );

  Widget canvas() {
    final multiDay = endDate != null && !sameDay(date, endDate!);
    final days = multiDay ? endDate!.difference(date).inDays + 1 : 1;
    final shownTags = tags.take(6).toList();
    final extraTags = tags.length - shownTags.length;
    final people = guests.where((g) => g.trim().isNotEmpty).toList();

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: _minHeight),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: planGradient(background),
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: ClipRect(
          child: Stack(
            children: [
              // Dot-grid texture, a soft light sweep and a faded compass.
              Positioned.fill(child: CustomPaint(painter: _DotGridPainter())),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Colors.white.withAlpha(36), Colors.transparent],
                      stops: const [0, 0.45],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                ),
              ),
              Positioned(
                right: -44,
                bottom: -34,
                child: Icon(
                  Icons.explore_rounded,
                  size: 210,
                  color: Colors.white.withAlpha(22),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(_padding),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.explore_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'OUTLY',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 2.4,
                            fontSize: 13,
                          ),
                        ),
                        const Spacer(),
                        if (status.isNotEmpty)
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(30),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 5,
                              ),
                              child: Text(
                                status.toUpperCase(),
                                style: TextStyle(
                                  color: _deep,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 1.6,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        dateTile(multiDay),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                longDateRange(date, endDate),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  height: 1.25,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              if (multiDay)
                                Padding(
                                  padding: const EdgeInsets.only(top: 3),
                                  child: Text(
                                    '$days days',
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              if (weatherText.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 10),
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: Colors.white.withAlpha(40),
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 7,
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Icon(
                                            weatherIconFor(weatherCode),
                                            color: Colors.white,
                                            size: 16,
                                          ),
                                          const SizedBox(width: 6),
                                          Flexible(
                                            child: Text(
                                              weatherText,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 12,
                                                height: 1.2,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    Text(
                      name.trim().isEmpty ? 'Untitled gala' : name.trim(),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 34,
                        height: 1.04,
                        letterSpacing: -0.8,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    if (shownTags.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          ...shownTags.map(tagPill),
                          if (extraTags > 0) tagPill('+$extraTags'),
                        ],
                      ),
                    ],
                    const SizedBox(height: 26),
                    if (locations.isNotEmpty) ...[
                      caption('ITINERARY'),
                      timeline(multiDay),
                      const SizedBox(height: 26),
                    ],
                    if (people.isNotEmpty) ...[
                      caption('WHO\'S COMING · ${people.length}'),
                      avatarStack(people),
                      const SizedBox(height: 10),
                      Text(
                        people.map((p) => p.trim()).join(', '),
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          height: 1.35,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 26),
                    ],
                    if (plan.trim().isNotEmpty) ...[
                      caption('THE PLAN'),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white.withAlpha(34),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: Colors.white24),
                        ),
                        child: Text(
                          plan.trim(),
                          maxLines: 12,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            height: 1.4,
                          ),
                        ),
                      ),
                      const SizedBox(height: 26),
                    ],
                    dashedLine(),
                    const SizedBox(height: 14),
                    const Row(
                      children: [
                        Text(
                          'Planned with Outly',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.4,
                          ),
                        ),
                        Spacer(),
                        Icon(Icons.north_east_rounded, color: Colors.white70, size: 16),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DotGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.white.withAlpha(26);
    for (var y = 14.0; y < size.height; y += 22) {
      for (var x = 14.0; x < size.width; x += 22) {
        canvas.drawCircle(Offset(x, y), 1.3, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Backgrounds offered for the plan image. The first is the original green.
const planBackgrounds = <(String, int)>[
  ('Forest', 0),
  ('Ocean', 0xFF1565C0),
  ('Teal', 0xFF00796B),
  ('Grape', 0xFF6A1B9A),
  ('Rose', 0xFFC2185B),
  ('Sunset', 0xFFE65100),
  ('Slate', 0xFF455A64),
  ('Midnight', 0xFF1A237E),
  ('Charcoal', 0xFF263238),
];

/// Deep-to-light gradient for a plan background colour.
List<Color> planGradient(int value) {
  if (value == 0) return const [brandDark, brand];
  final base = Color(value);
  final hsl = HSLColor.fromColor(base);
  final deep = hsl.withLightness((hsl.lightness * 0.62).clamp(0.0, 1.0).toDouble());
  return [deep.toColor(), base];
}

/// Drop bar for choosing the plan image background: collapsed it shows the
/// current colour, tapped it opens the row of colour dots.
class PlanBackgroundPicker extends StatefulWidget {
  const PlanBackgroundPicker({
    super.key,
    required this.value,
    required this.onChanged,
  });
  final int value;
  final ValueChanged<int> onChanged;

  @override
  State<PlanBackgroundPicker> createState() => _PlanBackgroundPickerState();
}

class _PlanBackgroundPickerState extends State<PlanBackgroundPicker> {
  bool open = false;

  Widget dot(BuildContext context, (String, int) option, {double size = 40}) {
    final selected = option.$2 == widget.value;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: planGradient(option.$2),
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(
          color: selected
              ? Theme.of(context).colorScheme.onSurface
              : Colors.transparent,
          width: 2.5,
        ),
      ),
      child: selected
          ? Icon(Icons.check_rounded, color: Colors.white, size: size / 2)
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final current = planBackgrounds.firstWhere(
      (option) => option.$2 == widget.value,
      orElse: () => planBackgrounds.first,
    );
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(16),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(() => open = !open),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  const Icon(Icons.palette_outlined, size: 20),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Customize background',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  Text(current.$1, style: TextStyle(color: scheme.outline)),
                  const SizedBox(width: 8),
                  dot(context, current, size: 22),
                  const SizedBox(width: 4),
                  AnimatedRotation(
                    turns: open ? 0.5 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: const Icon(Icons.keyboard_arrow_down_rounded),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: open
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(14, 2, 14, 14),
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        for (final option in planBackgrounds)
                          Tooltip(
                            message: option.$1,
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: () => widget.onChanged(option.$2),
                              child: dot(context, option),
                            ),
                          ),
                      ],
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}
