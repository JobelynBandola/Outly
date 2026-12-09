import '../models/gala.dart';
import 'format.dart';
import 'schedule.dart';

/// What a calendar needs to know about a gala, independent of file format.
/// Used by the direct "add to my calendar" flow.
class CalendarEntry {
  const CalendarEntry({
    required this.title,
    required this.description,
    required this.location,
    required this.start,
    required this.end,
    required this.allDay,
  });

  final String title;
  final String description;
  final String location;
  final DateTime start;

  /// For all-day entries this is the last day itself (inclusive).
  final DateTime end;
  final bool allDay;
}

/// A one-day gala whose stops have times becomes a timed entry running from
/// the first to the last timed stop. Everything else is an all-day entry
/// covering each day of the outing. The itinerary goes in the description.
CalendarEntry galaToCalendarEntry(Gala gala, {List<String> guests = const []}) {
  final (start, end, allDay) = _slot(gala);
  final places = gala.places;
  return CalendarEntry(
    title: gala.name.isEmpty ? 'Outly gala' : gala.name,
    description: _description(gala, guests),
    location: places.isNotEmpty ? places.first.name : gala.location,
    start: start,
    end: end,
    allDay: allDay,
  );
}

String _description(Gala gala, List<String> guests) {
  final places = gala.places;
  final start = DateTime(gala.date.year, gala.date.month, gala.date.day);
  final days = gala.dayCount;
  final description = StringBuffer();
  for (var i = 0; i < places.length; i++) {
    final stop = places[i];
    final when = [
      if (days > 1) 'Day ${stopDay(stop, start) + 1}',
      if (stop.time.isNotEmpty) timeLabel(stop.time),
    ].join(' ');
    description.writeln('${i + 1}. ${when.isEmpty ? '' : '$when - '}${stop.name}');
  }
  if (guests.isNotEmpty) {
    description
      ..writeln()
      ..writeln("Who's coming: ${guests.join(', ')}");
  }
  if (gala.plan.trim().isNotEmpty) {
    description
      ..writeln()
      ..writeln(gala.plan.trim());
  }
  return description.toString().trim();
}

/// (start, inclusive end, allDay). Timed only for one-day galas with times.
(DateTime, DateTime, bool) _slot(Gala gala) {
  final start = DateTime(gala.date.year, gala.date.month, gala.date.day);
  final days = gala.dayCount;
  final times = [
    for (final stop in gala.places)
      if (parseTime(stop.time) != null) parseTime(stop.time)!,
  ].map((t) => t.hour * 60 + t.minute).toList()..sort();

  if (days == 1 && times.isNotEmpty) {
    final from = start.add(Duration(minutes: times.first));
    var to = start.add(Duration(minutes: times.last + 60));
    if (!to.isAfter(from)) to = from.add(const Duration(hours: 1));
    return (from, to, false);
  }
  return (start, addDays(start, days - 1), true);
}
