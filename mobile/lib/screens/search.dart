import 'dart:async';

import 'package:flutter/material.dart';

import '../main.dart';
import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import '../widgets.dart';
import 'login.dart';
import 'month.dart';
import 'results.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  static const _currencies = {'MAD': 'DH', 'EUR': '€', 'USD': r'$', 'GBP': '£', 'CAD': r'C$', 'AED': 'AED', 'SAR': 'SAR'};

  late SearchQuery _query = SearchQuery(month: DateTime(DateTime.now().year, DateTime.now().month + 1));

  void _set(SearchQuery query) => setState(() => _query = query);

  bool get _ready =>
      _query.origin != null &&
      _query.destination != null &&
      (_query.flexible || (_query.depart != null && (!_query.roundTrip || _query.returnDate != null)));

  Future<void> _choosePlace(bool origin) async {
    final place = await Navigator.of(context).push<Place>(MaterialPageRoute(
        fullscreenDialog: true, builder: (_) => PlacePicker(title: S.of(context)(origin ? 'from' : 'to'))));
    if (place != null) _set(origin ? _query.copyWith(origin: place) : _query.copyWith(destination: place));
  }

  Future<void> _chooseMonth() async {
    final s = S.of(context);
    final now = DateTime.now();
    final months = [
      for (var month = DateTime(now.year, now.month); month.year <= now.year + 1; month = DateTime(month.year, month.month + 1))
        month
    ];
    final month = await showChoices(
        context, s('month'), [for (final month in months) Choice(month, s.month(month))], _query.month);
    if (month != null) _set(_query.copyWith(month: month.value));
  }

  static String _stopsText(S s, int? stops) => s(switch (stops) {
        null => 'anyStops',
        0 => 'direct',
        1 => 'upToOne',
        _ => 'upToTwo',
      });

  Future<void> _chooseStops() async {
    final s = S.of(context);
    final stops = await showChoices<int?>(
        context,
        s('stopsLabel'),
        [
          Choice(null, _stopsText(s, null), detail: s('anyStopsText'), icon: Icons.all_inclusive),
          Choice(0, _stopsText(s, 0), detail: s('directText'), icon: Icons.trending_flat),
          Choice(1, _stopsText(s, 1), detail: s('upToOneText'), icon: Icons.looks_one_outlined),
          Choice(2, _stopsText(s, 2), detail: s('upToTwoText'), icon: Icons.looks_two_outlined),
        ],
        _query.maxStops);
    if (stops != null) _set(_query.withMaxStops(stops.value));
  }

  Future<void> _chooseCurrency() async {
    final s = S.of(context);
    final currency = await showChoices(
        context,
        s('currency'),
        [
          for (final MapEntry(key: code, value: sign) in _currencies.entries)
            Choice(code, s('currency$code'), detail: code, badge: sign)
        ],
        _query.currency);
    if (currency != null) _set(_query.copyWith(currency: currency.value));
  }

  Future<void> _chooseDates() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final last = today.add(const Duration(days: 330));
    if (_query.roundTrip) {
      final range = await showDateRangePicker(
        context: context,
        firstDate: today,
        lastDate: last,
        initialDateRange: _query.depart != null && _query.returnDate != null
            ? DateTimeRange(start: _query.depart!, end: _query.returnDate!)
            : null,
      );
      if (range != null) _set(_query.withDates(range.start, range.end));
    } else {
      final date = await showDatePicker(
          context: context, firstDate: today, lastDate: last, initialDate: _query.depart ?? today);
      if (date != null) _set(_query.withDates(date, null));
    }
  }

  Future<void> _chooseTravellers() => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (context) => StatefulBuilder(builder: (context, refresh) {
          final s = S.of(context);
          void update(SearchQuery query) {
            _set(query);
            refresh(() {});
          }

          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                _Stepper(
                    label: s('adults'),
                    value: _query.adults,
                    min: 1,
                    max: 9,
                    onChanged: (value) => update(_query.copyWith(adults: value))),
                _Stepper(
                    label: s('children'),
                    value: _query.children,
                    min: 0,
                    max: 9,
                    onChanged: (value) => update(_query.copyWith(children: value))),
                const SizedBox(height: 12),
                Text(s('cabin'), style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 4, children: [
                  for (final cabin in Cabin.values)
                    ChoiceChip(
                      label: Text(s(cabin.name)),
                      selected: _query.cabin == cabin,
                      onSelected: (_) => update(_query.copyWith(cabin: cabin)),
                    ),
                ]),
                const SizedBox(height: 20),
                FilledButton(onPressed: () => Navigator.pop(context), child: Text(s('done'))),
              ]),
            ),
          );
        }),
      );

  void _search() => Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => _query.flexible ? MonthScreen(query: _query) : ResultsScreen(query: _query)));

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final dates = _query.depart == null || (_query.roundTrip && _query.returnDate == null)
        ? s('chooseDates')
        : [s.day(_query.depart!), if (_query.roundTrip) s.day(_query.returnDate!)].join(' – ');
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: const Row(children: [
          BrandMark(),
          SizedBox(width: 10),
          Text('VeoFlights', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        ]),
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        _Segments(
          selected: _query.flexible,
          options: {true: s('wholeMonth'), false: s('exactDates')},
          onChanged: (value) => _set(_query.copyWith(flexible: value)),
        ),
        const SizedBox(height: 10),
        _Segments(
          selected: _query.roundTrip,
          options: {true: s('roundTrip'), false: s('oneWay')},
          onChanged: (value) => _set(_query.copyWith(roundTrip: value)),
        ),
        const SizedBox(height: 14),
        Panel(
          padding: EdgeInsets.zero,
          child: Column(children: [
            Stack(alignment: AlignmentDirectional.centerEnd, children: [
              Column(children: [
                _Field(
                    icon: Icons.flight_takeoff,
                    label: s('from'),
                    value: _query.origin?.name ?? s('choosePlace'),
                    empty: _query.origin == null,
                    onTap: () => _choosePlace(true)),
                const Divider(height: 1),
                _Field(
                    icon: Icons.flight_land,
                    label: s('to'),
                    value: _query.destination?.name ?? s('choosePlace'),
                    empty: _query.destination == null,
                    onTap: () => _choosePlace(false)),
              ]),
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 12),
                child: IconButton.outlined(
                  tooltip: s('swap'),
                  style: IconButton.styleFrom(
                      backgroundColor: Colors.white, side: const BorderSide(color: Palette.line)),
                  onPressed: _query.origin == null || _query.destination == null
                      ? null
                      : () => _set(_query.copyWith(origin: _query.destination, destination: _query.origin)),
                  icon: const Icon(Icons.swap_vert),
                ),
              ),
            ]),
            const Divider(height: 1),
            if (_query.flexible) ...[
              _Field(
                  icon: Icons.calendar_month_outlined,
                  label: s('month'),
                  value: s.month(_query.month),
                  onTap: _chooseMonth),
              if (_query.roundTrip) ...[
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(16, 6, 8, 6),
                  child: _Stepper(
                    icon: Icons.hotel_outlined,
                    label: s.nights(_query.stayDays),
                    value: _query.stayDays,
                    min: 1,
                    max: 60,
                    showValue: false,
                    onChanged: (value) => _set(_query.copyWith(stayDays: value)),
                  ),
                ),
              ],
            ] else
              _Field(
                  icon: Icons.calendar_month_outlined,
                  label: s(_query.roundTrip ? 'dates' : 'date'),
                  value: dates,
                  empty: dates == s('chooseDates'),
                  onTap: _chooseDates),
            const Divider(height: 1),
            _Field(
                icon: Icons.person_outline, label: s('travellers'), value: s.travellers(_query), onTap: _chooseTravellers),
          ]),
        ),
        const SizedBox(height: 14),
        Panel(
          padding: EdgeInsets.zero,
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                  child: _Field(
                      icon: Icons.connecting_airports,
                      label: s('stopsLabel'),
                      value: _stopsText(s, _query.maxStops),
                      onTap: _chooseStops)),
              const VerticalDivider(width: 1),
              Expanded(
                  child: _Field(
                      icon: Icons.payments_outlined,
                      label: s('currency'),
                      value: _query.currency,
                      onTap: _chooseCurrency)),
            ]),
          ),
        ),
        const SizedBox(height: 18),
        FilledButton(
            onPressed: _ready ? _search : null, child: Text(s(_query.flexible ? 'searchMonth' : 'searchFlights'))),
      ]),
    );
  }
}

class _Segments extends StatelessWidget {
  const _Segments({required this.selected, required this.options, required this.onChanged});
  final bool selected;
  final Map<bool, String> options;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SegmentedButton<bool>(
        showSelectedIcon: false,
        segments: [
          for (final option in options.entries)
            ButtonSegment(value: option.key, label: Text(option.value, overflow: TextOverflow.ellipsis))
        ],
        selected: {selected},
        onSelectionChanged: (value) => onChanged(value.first),
      );
}

class _Field extends StatelessWidget {
  const _Field(
      {required this.icon, required this.label, required this.value, required this.onTap, this.empty = false});
  final IconData icon;
  final String label, value;
  final bool empty;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(children: [
            Icon(icon, color: Palette.muted),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: const TextStyle(fontSize: 12, color: Palette.muted)),
                const SizedBox(height: 2),
                Text(value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: empty ? FontWeight.w400 : FontWeight.w600,
                        color: empty ? Palette.muted : Palette.ink)),
              ]),
            ),
          ]),
        ),
      );
}

class _Stepper extends StatelessWidget {
  const _Stepper(
      {required this.label,
      required this.value,
      required this.min,
      required this.max,
      required this.onChanged,
      this.icon,
      this.showValue = true});
  final IconData? icon;
  final String label;
  final int value, min, max;
  final bool showValue;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Row(children: [
      if (icon != null) ...[Icon(icon, color: Palette.muted), const SizedBox(width: 14)],
      Expanded(child: Text(label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
      IconButton(
          tooltip: s('fewer'),
          onPressed: value > min ? () => onChanged(value - 1) : null,
          icon: const Icon(Icons.remove_circle_outline)),
      if (showValue)
        SizedBox(width: 28, child: Text('$value', textAlign: TextAlign.center, style: const TextStyle(fontSize: 17))),
      IconButton(
          tooltip: s('more'),
          onPressed: value < max ? () => onChanged(value + 1) : null,
          icon: const Icon(Icons.add_circle_outline)),
    ]);
  }
}

class PlacePicker extends StatefulWidget {
  const PlacePicker({super.key, required this.title});
  final String title;

  @override
  State<PlacePicker> createState() => _PlacePickerState();
}

class _PlacePickerState extends State<PlacePicker> {
  Timer? _timer;
  String _text = '';
  List<Place>? _places;
  Object? _error;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _changed(String value) {
    _timer?.cancel();
    _text = value.trim();
    if (_text.length < 2) {
      setState(() => _places = _error = null);
      return;
    }
    _timer = Timer(const Duration(milliseconds: 250), _load);
  }

  Future<void> _load() async {
    final text = _text;
    try {
      final places = await AppState.of(context).api.places(text);
      // An older, slower answer must not replace the one for the current text.
      if (mounted && text == _text) {
        setState(() {
          _places = places;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted && text == _text) setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final places = _places;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            autofocus: true,
            autocorrect: false,
            decoration: InputDecoration(hintText: s('choosePlace'), prefixIcon: const Icon(Icons.search)),
            onChanged: _changed,
          ),
        ),
        Expanded(
          child: _error != null
              ? MessageView(
                  icon: Icons.cloud_off_outlined,
                  text: errorText(context, _error!),
                  action: OutlinedButton(onPressed: _load, child: Text(s('retry'))))
              : places == null || places.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(s(places == null ? 'placeHint' : 'noPlace'),
                          style: const TextStyle(color: Palette.muted)))
                  : ListView.separated(
                      itemCount: places.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final place = places[index];
                        return ListTile(
                          tileColor: Colors.white,
                          leading: Icon(switch (place.type) {
                            'Airport' => Icons.flight,
                            'City' => Icons.location_city,
                            _ => Icons.public,
                          }),
                          title: Text(place.name),
                          subtitle: Text(place.detail),
                          onTap: () => Navigator.pop(context, place),
                        );
                      },
                    ),
        ),
      ]),
    );
  }
}
