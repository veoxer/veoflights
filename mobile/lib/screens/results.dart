import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../main.dart';
import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import '../widgets.dart';
import 'alert_sheet.dart';

enum _Sort { price, duration, departure }

class ResultsScreen extends StatefulWidget {
  const ResultsScreen({super.key, required this.query});
  final SearchQuery query;

  @override
  State<ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends State<ResultsScreen> {
  _Sort _sort = _Sort.price;

  List<Offer> _sorted(List<Offer> offers) {
    final far = DateTime(9999);
    return [...offers.where((offer) => !offer.isReturn)]..sort((a, b) => switch (_sort) {
          _Sort.price => a.price.compareTo(b.price),
          _Sort.duration => a.duration.compareTo(b.duration),
          _Sort.departure => (a.departTime ?? far).compareTo(b.departTime ?? far),
        });
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final query = widget.query;
    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          RouteTitle(query.origin!.shortName, query.destination!.shortName, style: const TextStyle(fontSize: 18)),
          Text([s.day(query.depart!), if (query.returnDate != null) s.day(query.returnDate!)].join(' – '),
              style: const TextStyle(fontSize: 13, color: Color(0xFFB9BEC9))),
        ]),
      ),
      body: Loader<List<Offer>>(
        load: () => AppState.of(context).api.search(query),
        builder: (context, all) {
          final offers = _sorted(all);
          if (offers.isEmpty) return MessageView(mascot: Mood.asleep, text: s('noFlights'));
          final lowest = offers.map((offer) => offer.price).reduce((a, b) => a < b ? a : b);
          return ListView(padding: const EdgeInsets.all(16), children: [
            Wrap(spacing: 8, children: [
              for (final (sort, label) in [
                (_Sort.price, 'sortPrice'),
                (_Sort.duration, 'sortDuration'),
                (_Sort.departure, 'sortDeparture')
              ])
                ChoiceChip(
                    label: Text(s(label)), selected: _sort == sort, onSelected: (_) => setState(() => _sort = sort)),
            ]),
            const SizedBox(height: 10),
            for (final offer in offers) ...[
              OfferCard(offer,
                  roundTrip: query.roundTrip,
                  isLowest: offer.price == lowest,
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => OfferScreen(offer, query)))),
              const SizedBox(height: 10),
            ],
            const SizedBox(height: 6),
            OutlinedButton.icon(
              onPressed: () => showAlertSheet(context, query, suggested: lowest),
              icon: const Icon(Icons.notifications_outlined),
              label: Text(s('watchPrice')),
            ),
          ]);
        },
      ),
    );
  }
}

class OfferCard extends StatelessWidget {
  const OfferCard(this.offer, {super.key, required this.onTap, this.roundTrip = false, this.isLowest = false});
  final Offer offer;
  final VoidCallback? onTap;
  final bool roundTrip, isLowest;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    const muted = TextStyle(fontSize: 13, color: Palette.muted);
    Widget end(DateTime? time, String code, CrossAxisAlignment alignment) =>
        Column(crossAxisAlignment: alignment, children: [
          Text(s.time(time), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
          Text(code, style: muted),
        ]);
    return Panel(
      onTap: onTap,
      child: Column(children: [
        Row(children: [
          _AirlineLogo(offer),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(offer.airline, style: const TextStyle(fontWeight: FontWeight.w600)),
              Text(offer.flightNumber, style: muted),
            ]),
          ),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            PriceText(offer.price, offer.currency, color: isLowest ? Palette.low : null),
            if (roundTrip) Text(s('roundTripPrice'), style: muted),
          ]),
        ]),
        const SizedBox(height: 14),
        Row(children: [
          end(offer.departTime, offer.fromCode, CrossAxisAlignment.start),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Column(children: [
                Text(s.duration(offer.duration), style: muted),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 3),
                  child: Row(children: [
                    Expanded(child: Divider(height: 8, thickness: 1.5, color: Color(0xFFA9AEB9))),
                    Icon(Icons.circle, size: 8),
                  ]),
                ),
                Text(s.stops(offer.stops), style: muted),
              ]),
            ),
          ),
          end(offer.arriveTime, offer.toCode, CrossAxisAlignment.end),
        ]),
      ]),
    );
  }
}

class _AirlineLogo extends StatelessWidget {
  const _AirlineLogo(this.offer);
  final Offer offer;

  @override
  Widget build(BuildContext context) {
    final initials = Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: Palette.paper, borderRadius: BorderRadius.circular(6)),
      child: Text(offer.airline.characters.take(2).toString().toUpperCase(),
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
    );
    final url = offer.logoUrl;
    return url == null || !url.startsWith('https://')
        ? initials
        : Image.network(url, width: 36, height: 36, fit: BoxFit.contain, errorBuilder: (_, _, _) => initials);
  }
}

/// The stops of one flight and, for a round trip, its return flights.
class OfferScreen extends StatefulWidget {
  const OfferScreen(this.offer, this.query, {super.key, this.outbound});
  final Offer offer;
  final SearchQuery query;

  /// The outbound flight chosen before this return flight.
  final Offer? outbound;

  @override
  State<OfferScreen> createState() => _OfferScreenState();
}

class _OfferScreenState extends State<OfferScreen> {
  // Loading return flights costs one provider search, so it waits for a tap.
  bool _showReturns = false;
  bool _opening = false;

  /// "Royal Air Maroc" when it flies the whole trip, otherwise null.
  String? get _airline {
    final airlines = {
      for (final offer in [if (widget.outbound != null) widget.outbound!, widget.offer]) ...[
        offer.airline,
        for (final leg in offer.legs)
          for (final segment in leg.segments) segment.airline,
      ]
    }..remove('');
    return airlines.length == 1 ? airlines.first : null;
  }

  /// Costs one provider search, so it only runs on a tap.
  Future<void> _book() async {
    final s = S.of(context);
    final api = AppState.of(context).api;
    setState(() => _opening = true);
    try {
      final links = await api.bookingLinks(widget.offer, widget.query, outbound: widget.outbound);
      if (!mounted) return;
      setState(() => _opening = false);
      if (links.isEmpty) return showMessage(context, s('noAirlineLink'));
      final link = links.length == 1
          ? links.single
          : (await showChoices<BookingLink>(
                  context,
                  s('chooseAirline'),
                  [
                    for (final link in links)
                      Choice(link, link.airline,
                          detail: [
                            if (link.part != null) s(link.part == 'Returning' ? 'returnTicket' : 'outboundTicket'),
                            if (link.price != null) s.money(link.price!, link.currency),
                          ].join(' · '),
                          icon: link.part == 'Returning' ? Icons.flight_land : Icons.flight_takeoff)
                  ],
                  null))
              ?.value;
      if (link == null) return;
      final opened = await launchUrl(api.bookingPage(link), mode: LaunchMode.externalApplication);
      if (!opened && mounted) showMessage(context, s('serverError'));
    } catch (error) {
      if (mounted) showMessage(context, errorText(context, error));
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final offer = widget.offer;
    final canReturn = !offer.isReturn && offer.returnDate != null && (offer.departureToken ?? '').isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: RouteTitle(offer.fromCode, offer.toCode)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        OfferCard(offer, onTap: null, roundTrip: offer.returnDate != null || offer.isReturn),
        const SizedBox(height: 12),
        for (final leg in offer.legs) Panel(child: _Itinerary(leg)),
        if ((offer.bookingToken ?? '').isNotEmpty) ...[
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _opening ? null : _book,
            icon: _opening
                ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2.5))
                : const Icon(Icons.airplane_ticket_outlined),
            label: Text(_airline == null ? s('bookAirline') : s('bookWith', _airline), overflow: TextOverflow.ellipsis),
          ),
          const SizedBox(height: 6),
          Text(s('bookText'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: Palette.muted)),
        ],
        if (offer.bookingUri != null) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => launchUrl(offer.bookingUri!, mode: LaunchMode.externalApplication),
            icon: const Icon(Icons.open_in_new),
            label: Text(s('openBooking')),
          ),
        ],
        if (canReturn && !_showReturns) ...[
          const SizedBox(height: 12),
          FilledButton(onPressed: () => setState(() => _showReturns = true), child: Text(s('showReturns'))),
        ],
        if (_showReturns) ...[
          const SizedBox(height: 24),
          Text('${s('returnFlights')} · ${s.day(offer.returnDate!)}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          Loader<List<Offer>>(
            load: () => AppState.of(context).api.returnFlights(offer, widget.query),
            builder: (context, offers) => offers.isEmpty
                ? MessageView(mascot: Mood.asleep, text: s('noReturns'))
                : Column(children: [
                    for (final item in offers) ...[
                      OfferCard(item,
                          roundTrip: true,
                          onTap: () =>
                              Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => OfferScreen(item, widget.query, outbound: offer)))),
                      const SizedBox(height: 10),
                    ],
                  ]),
          ),
        ],
      ]),
    );
  }
}

class _Itinerary extends StatelessWidget {
  const _Itinerary(this.leg);
  final Leg leg;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    const muted = TextStyle(fontSize: 13, color: Palette.muted);
    Widget stop(Stopover stop) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 58, child: Text(s.time(stop.time), style: const TextStyle(fontWeight: FontWeight.w600))),
          Expanded(child: Text(stop.name == stop.code ? stop.code : '${stop.name} (${stop.code})')),
        ]);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (index, segment) in leg.segments.indexed) ...[
        stop(segment.from),
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 58, top: 6, bottom: 6),
          child: Text(
              [s.duration(segment.duration), segment.airline, segment.flightNumber, segment.airplane]
                  .where((text) => text.isNotEmpty)
                  .join(' · '),
              style: muted),
        ),
        stop(segment.to),
        if (index < leg.layovers.length)
          Container(
            margin: const EdgeInsets.symmetric(vertical: 12),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: Palette.paper, borderRadius: BorderRadius.circular(6)),
            child: Text(
                '${s('layover', leg.layovers[index].name)} · ${s.duration(leg.layovers[index].duration)}',
                style: const TextStyle(fontSize: 13)),
          ),
      ],
    ]);
  }
}
