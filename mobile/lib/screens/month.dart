import 'package:flutter/material.dart';

import '../main.dart';
import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import '../widgets.dart';
import 'alert_sheet.dart';
import 'results.dart';

/// A month of fares. Loading it costs one provider search, whatever the number of days.
class MonthScreen extends StatefulWidget {
  const MonthScreen({super.key, required this.query});
  final SearchQuery query;

  @override
  State<MonthScreen> createState() => _MonthScreenState();
}

class _MonthScreenState extends State<MonthScreen> {
  late SearchQuery _query = widget.query;

  void _openDay(CalendarFare fare) => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => ResultsScreen(query: _query.forDay(fare))));

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final now = DateTime.now();
    final previous = DateTime(_query.month.year, _query.month.month - 1);
    final next = DateTime(_query.month.year, _query.month.month + 1);
    return Scaffold(
      appBar: AppBar(title: RouteTitle(_query.origin!.shortName, _query.destination!.shortName)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Row(children: [
          IconButton(
              tooltip: s('previousMonth'),
              onPressed: previous.isBefore(DateTime(now.year, now.month))
                  ? null
                  : () => setState(() => _query = _query.copyWith(month: previous)),
              icon: const Icon(Icons.chevron_left)),
          Expanded(
            child: Column(children: [
              Text(s.month(_query.month), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
              if (_query.roundTrip) Text(s.nights(_query.stayDays), style: const TextStyle(color: Palette.muted)),
            ]),
          ),
          IconButton(
              tooltip: s('nextMonth'),
              onPressed: next.year > now.year + 1 ? null : () => setState(() => _query = _query.copyWith(month: next)),
              icon: const Icon(Icons.chevron_right)),
        ]),
        const SizedBox(height: 12),
        Loader<FareCalendar>(
          key: ValueKey(_query.month),
          load: () => AppState.of(context).api.calendar(_query),
          builder: (context, calendar) {
            final cheapest = calendar.cheapest;
            if (cheapest == null) return MessageView(icon: Icons.event_busy_outlined, text: s('noFares'));
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Panel(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(s('cheapestDay'), style: const TextStyle(color: Palette.muted)),
                  Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: PriceText(cheapest.price, cheapest.currency, size: 34, color: Palette.low)),
                  Text([
                    s.day(cheapest.departDate),
                    if (cheapest.returnDate != null) s('returnOn', s.day(cheapest.returnDate!)),
                  ].join(' · ')),
                  const SizedBox(height: 14),
                  FilledButton(onPressed: () => _openDay(cheapest), child: Text(s('seeFlights'))),
                ]),
              ),
              const SizedBox(height: 12),
              MonthGrid(month: _query.month, calendar: calendar, onDay: _openDay),
              const SizedBox(height: 12),
              Text(s(calendar.indicative ? 'calendarIndicative' : 'calendarHint'),
                  style: const TextStyle(color: Palette.muted, height: 1.4)),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () => showAlertSheet(context, _query, suggested: cheapest.price),
                icon: const Icon(Icons.notifications_outlined),
                label: Text(s('watchPrice')),
              ),
            ]);
          },
        ),
      ]),
    );
  }
}

class MonthGrid extends StatelessWidget {
  const MonthGrid({super.key, required this.month, required this.calendar, required this.onDay});
  final DateTime month;
  final FareCalendar calendar;
  final ValueChanged<CalendarFare> onDay;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    // The week starts on Saturday in Arabic and on Monday otherwise, as on the website.
    final firstWeekday = s.language == 'ar' ? DateTime.saturday : DateTime.monday;
    final blanks = (month.weekday - firstWeekday + 7) % 7;
    final days = DateTime(month.year, month.month + 1, 0).day;
    final fares = {for (final fare in calendar.fares) fare.departDate.day: fare};
    final cheapest = calendar.cheapest;
    final cells = [
      for (var i = 0; i < blanks; i++) const SizedBox(),
      for (var day = 1; day <= days; day++) _Day(day, fares[day], fares[day] == cheapest && cheapest != null, onDay),
    ];
    while (cells.length % 7 != 0) {
      cells.add(const SizedBox());
    }
    return Panel(
      padding: const EdgeInsets.all(8),
      child: Column(children: [
        Row(children: [
          for (var i = 0; i < 7; i++)
            Expanded(
              child: Text(s.weekday(DateTime(2024, 1, firstWeekday + i)), // 1 January 2024 is a Monday
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.clip,
                  softWrap: false,
                  style: const TextStyle(fontSize: 11, color: Palette.muted)),
            ),
        ]),
        const SizedBox(height: 6),
        for (var row = 0; row < cells.length; row += 7)
          IntrinsicHeight(
            child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [for (final cell in cells.sublist(row, row + 7)) Expanded(child: cell)]),
          ),
      ]),
    );
  }
}

class _Day extends StatelessWidget {
  const _Day(this.day, this.fare, this.cheapest, this.onDay);
  final int day;
  final CalendarFare? fare;
  final bool cheapest;
  final ValueChanged<CalendarFare> onDay;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final fare = this.fare;
    final low = fare?.isLow ?? false;
    final textColor = cheapest ? Colors.white : fare == null ? const Color(0xFF9AA0AC) : Palette.ink;
    return Padding(
      padding: const EdgeInsets.all(2),
      child: Semantics(
        button: fare != null,
        label: fare == null ? null : '${s.day(fare.departDate)}, ${s.amount(fare.price)} ${fare.currency}',
        excludeSemantics: fare != null,
        onTap: fare == null ? null : () => onDay(fare),
        child: Material(
          color: cheapest ? Palette.low : low ? Palette.lowTint : fare == null ? Colors.white : Palette.paper,
          borderRadius: BorderRadius.circular(6),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: fare == null ? null : () => onDay(fare),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text('$day', style: TextStyle(fontSize: 12, color: textColor)),
                const SizedBox(height: 2),
                // Long prices shrink to stay on one line.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(fare == null ? '–' : s.amount(fare.price),
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: textColor)),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
