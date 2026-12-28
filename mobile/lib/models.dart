double? _double(Object? value) => (value as num?)?.toDouble();
DateTime? _date(Object? value) => value is String ? DateTime.tryParse(value) : null;

/// Reads a .NET TimeSpan: "02:30:00", or "1.02:30:00" when it lasts more than a day.
Duration parseDuration(Object? value) {
  final match = RegExp(r'^(?:(\d+)\.)?(\d+):(\d+)').firstMatch('$value');
  if (match == null) return Duration.zero;
  return Duration(days: int.parse(match[1] ?? '0'), hours: int.parse(match[2]!), minutes: int.parse(match[3]!));
}

String isoDate(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

class Place {
  const Place({required this.type, required this.code, required this.name, this.detail = '', this.typeLabel = ''});

  factory Place.fromJson(Map<String, dynamic> json) => Place(
        type: json['type'] as String,
        code: json['code'] as String,
        name: json['primary'] as String,
        detail: json['secondary'] as String? ?? '',
        typeLabel: json['typeLabel'] as String? ?? '',
      );

  final String type, code, name, detail, typeLabel;

  /// "CMN" for an airport, "Paris" for a city.
  String get shortName => type == 'Airport' ? code : name;
}

enum Cabin {
  economy,
  premiumEconomy,
  business,
  first;

  /// The name used by the server.
  String get api => name[0].toUpperCase() + name.substring(1);
}

/// What the user is looking for. With [flexible] on, [month] is used instead of the dates.
class SearchQuery {
  const SearchQuery({
    this.origin,
    this.destination,
    this.roundTrip = true,
    this.flexible = true,
    required this.month,
    this.stayDays = 7,
    this.depart,
    this.returnDate,
    this.adults = 1,
    this.children = 0,
    this.cabin = Cabin.economy,
    this.maxStops,
    this.currency = 'MAD',
  });

  final Place? origin, destination;
  final bool roundTrip, flexible;
  final DateTime month;
  final int stayDays;
  final DateTime? depart, returnDate;
  final int adults, children;
  final Cabin cabin;
  final int? maxStops;
  final String currency;

  SearchQuery copyWith({
    Place? origin,
    Place? destination,
    bool? roundTrip,
    bool? flexible,
    DateTime? month,
    int? stayDays,
    int? adults,
    int? children,
    Cabin? cabin,
    String? currency,
  }) =>
      SearchQuery(
        origin: origin ?? this.origin,
        destination: destination ?? this.destination,
        roundTrip: roundTrip ?? this.roundTrip,
        flexible: flexible ?? this.flexible,
        month: month ?? this.month,
        stayDays: stayDays ?? this.stayDays,
        depart: depart,
        returnDate: returnDate,
        adults: adults ?? this.adults,
        children: children ?? this.children,
        cabin: cabin ?? this.cabin,
        maxStops: maxStops,
        currency: currency ?? this.currency,
      );

  SearchQuery withDates(DateTime? depart, DateTime? returnDate) => _with(depart, returnDate, maxStops, flexible);
  SearchQuery withMaxStops(int? value) => _with(depart, returnDate, value, flexible);

  /// The exact-date search behind one day of the month calendar.
  SearchQuery forDay(CalendarFare fare) => _with(fare.departDate, fare.returnDate, maxStops, false);

  SearchQuery _with(DateTime? depart, DateTime? returnDate, int? maxStops, bool flexible) => SearchQuery(
        origin: origin,
        destination: destination,
        roundTrip: roundTrip,
        flexible: flexible,
        month: month,
        stayDays: stayDays,
        depart: depart,
        returnDate: returnDate,
        adults: adults,
        children: children,
        cabin: cabin,
        maxStops: maxStops,
        currency: currency,
      );

  Map<String, dynamic> toJson() => {
        'originType': origin!.type,
        'originCode': origin!.code,
        'destinationType': destination!.type,
        'destinationCode': destination!.code,
        'roundTrip': roundTrip,
        'flexible': flexible,
        if (flexible) ...{
          'year': month.year,
          'month': month.month,
          if (roundTrip) 'stayDays': stayDays,
        } else ...{
          'departDate': isoDate(depart!),
          if (roundTrip) 'returnDate': isoDate(returnDate!),
        },
        'adults': adults,
        'children': children,
        'cabin': cabin.api,
        'maxStops': maxStops,
        'currency': currency,
      };
}

class CalendarFare {
  CalendarFare.fromJson(Map<String, dynamic> json)
      : departDate = DateTime.parse(json['departDate'] as String),
        returnDate = _date(json['returnDate']),
        price = _double(json['price'])!,
        currency = json['currency'] as String,
        isLow = json['isLow'] as bool? ?? false;

  final DateTime departDate;
  final DateTime? returnDate;
  final double price;
  final String currency;
  final bool isLow;
}

class FareCalendar {
  FareCalendar.fromJson(Map<String, dynamic> json)
      : fares = [for (final fare in json['fares'] as List) CalendarFare.fromJson(fare as Map<String, dynamic>)],
        indicative = json['indicative'] as bool? ?? false;

  final List<CalendarFare> fares;

  /// The prices are ones other travellers saw recently, not live ones.
  final bool indicative;

  CalendarFare? get cheapest =>
      fares.isEmpty ? null : fares.reduce((best, fare) => fare.price < best.price ? fare : best);
}

class Stopover {
  Stopover.fromJson(Map<String, dynamic> json)
      : name = json['name'] as String? ?? '',
        code = json['code'] as String? ?? '',
        time = _date(json['time']);

  final String name, code;
  final DateTime? time;
}

class Segment {
  Segment.fromJson(Map<String, dynamic> json)
      : from = Stopover.fromJson(json['departureAirport'] as Map<String, dynamic>),
        to = Stopover.fromJson(json['arrivalAirport'] as Map<String, dynamic>),
        duration = parseDuration(json['duration']),
        airline = json['airline'] as String? ?? '',
        flightNumber = json['flightNumber'] as String? ?? '',
        airplane = json['airplane'] as String? ?? '';

  final Stopover from, to;
  final Duration duration;
  final String airline, flightNumber, airplane;
}

class Layover {
  Layover.fromJson(Map<String, dynamic> json)
      : name = json['name'] as String? ?? '',
        code = json['code'] as String? ?? '',
        duration = parseDuration(json['duration']);

  final String name, code;
  final Duration duration;
}

class Leg {
  Leg.fromJson(Map<String, dynamic> json)
      : segments = [for (final item in json['segments'] as List) Segment.fromJson(item as Map<String, dynamic>)],
        layovers = [for (final item in json['layovers'] as List) Layover.fromJson(item as Map<String, dynamic>)];

  final List<Segment> segments;
  final List<Layover> layovers;
}

class Offer {
  Offer.fromJson(Map<String, dynamic> json)
      : airline = json['airline'] as String? ?? '',
        flightNumber = json['flightNumber'] as String? ?? '',
        origin = json['origin'] as String? ?? '',
        destination = json['destination'] as String? ?? '',
        departDate = DateTime.parse(json['departDate'] as String),
        returnDate = _date(json['returnDate']),
        price = _double(json['roundTripTotalPrice']) ?? _double(json['price'])!,
        currency = json['currency'] as String? ?? '',
        stops = json['stops'] as int? ?? 0,
        duration = parseDuration(json['duration']),
        logoUrl = json['airlineLogoUrl'] as String?,
        departureToken = json['departureToken'] as String?,
        bookingToken = json['bookingToken'] as String?,
        isReturn = '${json['resultKind']}'.toLowerCase() == 'return',
        legs = [for (final leg in json['itineraryLegs'] as List? ?? []) Leg.fromJson(leg as Map<String, dynamic>)],
        bookingUri = _httpsUri(json['bookingUrl']);

  static Uri? _httpsUri(Object? value) {
    final uri = Uri.tryParse('$value');
    return uri != null && uri.isScheme('https') && uri.host.isNotEmpty ? uri : null;
  }

  final String airline, flightNumber, origin, destination, currency;
  final DateTime departDate;
  final DateTime? returnDate;
  final double price;
  final int stops;
  final Duration duration;
  final String? logoUrl, departureToken, bookingToken;
  final bool isReturn;
  final List<Leg> legs;
  final Uri? bookingUri;

  DateTime? get departTime => legs.isEmpty || legs.first.segments.isEmpty ? null : legs.first.segments.first.from.time;
  DateTime? get arriveTime => legs.isEmpty || legs.first.segments.isEmpty ? null : legs.first.segments.last.to.time;
  String get fromCode => legs.isEmpty || legs.first.segments.isEmpty ? origin : legs.first.segments.first.from.code;
  String get toCode => legs.isEmpty || legs.first.segments.isEmpty ? destination : legs.first.segments.last.to.code;
}

/// An airline's own booking page for one flight.
class BookingLink {
  BookingLink.fromJson(Map<String, dynamic> json)
      : id = json['id'] as String,
        airline = json['airline'] as String,
        price = _double(json['price']),
        currency = json['currency'] as String? ?? '',
        part = json['part'] as String?;

  final String id, airline, currency;
  final double? price;

  /// 'Departing' or 'Returning' when each flight is a separate ticket.
  final String? part;
}

class PriceAlert {
  PriceAlert.fromJson(Map<String, dynamic> json)
      : id = json['id'] as int,
        origin = json['origin'] as String,
        destination = json['destination'] as String,
        departFrom = DateTime.parse(json['departFrom'] as String),
        returnFrom = _date(json['returnFrom']),
        month = json['flexibleDates'] == true && json['flexibleYear'] != null && json['flexibleMonth'] != null
            ? DateTime(json['flexibleYear'] as int, json['flexibleMonth'] as int)
            : null,
        stayDays = json['flexibleStayDays'] as int?,
        currency = json['currency'] as String,
        maxPrice = _double(json['maxPrice']),
        minPrice = _double(json['minPrice']),
        isActive = json['isActive'] as bool,
        lastCheckedAt = _date(json['lastCheckedAt'])?.toLocal(),
        lastPrice = _double(json['lastObservedPrice']);

  final int id;
  final String origin, destination, currency;
  final DateTime departFrom;
  final DateTime? returnFrom;

  /// Set when the alert watches a whole month.
  final DateTime? month;
  final int? stayDays;
  final double? maxPrice, minPrice;
  final bool isActive;
  final DateTime? lastCheckedAt;
  final double? lastPrice;
}

class Profile {
  Profile.fromJson(Map<String, dynamic> json)
      : email = json['email'] as String? ?? '',
        name = json['displayName'] as String? ?? '',
        isAdmin = json['isAdmin'] as bool? ?? false,
        twoStep = json['twoFactorEnabled'] as bool? ?? false;

  final String email, name;
  final bool isAdmin, twoStep;
}

/// What an administrator sees of the server settings. Keys and passwords are never included.
class AdminSettings {
  AdminSettings.fromJson(Map<String, dynamic> json)
      : this._(json, json['flights'] as Map<String, dynamic>, json['email'] as Map<String, dynamic>,
            json['limits'] as Map<String, dynamic>);

  AdminSettings._(Map<String, dynamic> json, Map<String, dynamic> flights, Map<String, dynamic> mail,
      Map<String, dynamic> limits)
      : searchEnabled = flights['enabled'] as bool,
        scanMinutes = flights['scanMinutes'] as int,
        travelpayoutsSaved = json['travelpayoutsSaved'] as bool,
        firebaseProject = json['firebaseProject'] as String?,
        mailHost = mail['smtpHost'] as String,
        mailPort = mail['smtpPort'] as int,
        mailTls = mail['useStartTls'] as bool,
        mailFrom = mail['fromAddress'] as String,
        mailUser = mail['userName'] as String,
        mailPasswordSaved = mail['passwordSaved'] as bool,
        maxAlerts = limits['maxAlertsPerUser'] as int,
        maxMonthAlerts = limits['maxFlexibleAlertsPerUser'] as int,
        maxDateAlerts = limits['maxSpecificAlertsPerUser'] as int;

  final bool searchEnabled, travelpayoutsSaved, mailTls, mailPasswordSaved;
  final int scanMinutes, mailPort, maxAlerts, maxMonthAlerts, maxDateAlerts;
  final String mailHost, mailFrom, mailUser;
  final String? firebaseProject;
}

class ApiKey {
  ApiKey.fromJson(Map<String, dynamic> json)
      : id = json['id'] as String,
        masked = json['maskedKey'] as String,
        searchesLeft = json['searchesLeft'] as int?;

  final String id, masked;
  final int? searchesLeft;
}

class ServerUser {
  ServerUser.fromJson(Map<String, dynamic> json)
      : id = json['id'] as String,
        email = json['email'] as String? ?? '',
        name = json['displayName'] as String? ?? '',
        isAdmin = json['isAdmin'] as bool,
        isLocked = json['isLocked'] as bool,
        isSelf = json['isSelf'] as bool;

  final String id, email, name;
  final bool isAdmin, isLocked, isSelf;
}
