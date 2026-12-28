using System.Globalization;
using System.Net;
using System.Text.Json;
using Microsoft.Extensions.Caching.Memory;

namespace FlightScanner.Features.Flights;

/// <summary>Who travels and how. Google prices return flights and bookings for exactly these passengers.</summary>
public sealed record TripPassengers(int Adults = 1, int Children = 0, CabinClass Cabin = CabinClass.Economy);

public sealed record BookingRequest(
    string BookingToken,
    string DepartureId,
    string ArrivalId,
    DateOnly OutboundDate,
    DateOnly? ReturnDate,
    TripPassengers Passengers,
    string Currency);

/// <summary>One airline's own booking page. Google opens it from a form, so the phone goes through /book/{Id}.</summary>
/// <param name="Part">"Departing" or "Returning" when each flight is a separate ticket, otherwise null.</param>
public sealed record BookingLink(string Id, string Airline, decimal? Price, string Currency, string? Part);

/// <summary>The form that Google's own "Continue" button sends.</summary>
public sealed record BookingForm(string Url, IReadOnlyList<KeyValuePair<string, string>> Fields);

public sealed partial class FlightSearchService
{
    // The links outlive the cached list, so a list read just before it expires still works.
    private static readonly TimeSpan BookingListDuration = TimeSpan.FromMinutes(10);
    private static readonly TimeSpan BookingFormDuration = TimeSpan.FromMinutes(20);

    public BookingForm? GetBookingForm(string id) => memoryCache.Get<BookingForm>(BookingFormKey(id));

    /// <summary>The airlines selling this flight on their own website. Costs one search, then nothing for ten minutes.</summary>
    public async Task<IReadOnlyList<BookingLink>> GetBookingLinksAsync(BookingRequest request, CancellationToken cancellationToken = default)
    {
        var cacheKey = $"booking|{request}";
        if (memoryCache.TryGetValue(cacheKey, out IReadOnlyList<BookingLink>? cached))
        {
            return cached!;
        }

        IReadOnlyList<BookingLink> links;
        if (UseDummyFlightData())
        {
            using var sample = JsonDocument.Parse(DummyBookingOptions);
            links = ReadBookingLinks(sample.RootElement, request.Currency);
        }
        else
        {
            var apiKeys = await LoadSerpApiKeysAsync(cancellationToken);
            if (apiKeys.Count == 0)
            {
                throw new FlightSearchUnavailableException(FlightSearchFailureReason.NotConfigured, "No SerpApi key is configured.");
            }

            // Not cancelled with the phone's request: the search is paid for, so its answer is kept for a second tap.
            using var document = await SendSerpApiAsync(apiKeys, apiKey => BuildSerpApiBookingUrl(apiKey, request), CancellationToken.None);
            links = ReadBookingLinks(document.RootElement, request.Currency);
        }

        memoryCache.Set(cacheKey, links, BookingListDuration);
        return links;
    }

    private IReadOnlyList<BookingLink> ReadBookingLinks(JsonElement root, string currency)
    {
        var options = ReadSerpApiOfferArray(root, "booking_options").ToList();

        // One fare per airline: the list repeats an airline for each of its fare types.
        var whole = options
            .Select(option => ReadBookingOption(option, "together"))
            .OfType<BookingOption>()
            .GroupBy(option => option.Airline, StringComparer.OrdinalIgnoreCase)
            .Select(airline => airline.MinBy(option => option.Price ?? decimal.MaxValue)!)
            .OrderBy(option => option.Price ?? decimal.MaxValue)
            .ToList();
        if (whole.Count > 0)
        {
            return whole.Select(option => StoreBookingLink(option, currency, null)).ToList();
        }

        // Separate tickets only make a trip when both can be booked.
        var pair = options
            .Select(option => (Departing: ReadBookingOption(option, "departing"), Returning: ReadBookingOption(option, "returning")))
            .Where(option => option.Departing is not null && option.Returning is not null)
            .OrderBy(option => (option.Departing!.Price ?? 0) + (option.Returning!.Price ?? 0))
            .FirstOrDefault();
        return pair.Departing is null || pair.Returning is null
            ? []
            : [StoreBookingLink(pair.Departing, currency, "Departing"), StoreBookingLink(pair.Returning, currency, "Returning")];
    }

    private BookingLink StoreBookingLink(BookingOption option, string currency, string? part)
    {
        var id = Convert.ToHexStringLower(System.Security.Cryptography.RandomNumberGenerator.GetBytes(16));
        memoryCache.Set(BookingFormKey(id), option.Form, BookingFormDuration);
        return new BookingLink(id, option.Airline, option.Price, currency, part);
    }

    /// <summary>Null for travel agencies and for airlines that only give a phone number.</summary>
    private static BookingOption? ReadBookingOption(JsonElement option, string part)
    {
        if (option.ValueKind != JsonValueKind.Object ||
            !option.TryGetProperty(part, out var seller) || seller.ValueKind != JsonValueKind.Object ||
            !seller.TryGetProperty("airline", out var isAirline) || isAirline.ValueKind != JsonValueKind.True ||
            !seller.TryGetProperty("booking_request", out var request) ||
            ReadString(seller, "book_with") is not { Length: > 0 } airline ||
            !Uri.TryCreate(ReadString(request, "url"), UriKind.Absolute, out var url) || url.Scheme != Uri.UriSchemeHttps)
        {
            return null;
        }

        var fields = (ReadString(request, "post_data") ?? "")
            .Split('&', StringSplitOptions.RemoveEmptyEntries)
            .Select(field => field.Split('=', 2))
            .Select(field => KeyValuePair.Create(WebUtility.UrlDecode(field[0]), field.Length > 1 ? WebUtility.UrlDecode(field[1]) : ""))
            .ToList();
        return new BookingOption(airline, TryGetDecimal(seller, "price", out var price) ? price : null, new BookingForm(url.AbsoluteUri, fields));
    }

    private static string BuildSerpApiBookingUrl(string apiKey, BookingRequest request)
    {
        var parameters = new Dictionary<string, string?>
        {
            ["engine"] = "google_flights",
            ["api_key"] = apiKey,
            ["type"] = request.ReturnDate is null ? "2" : "1",
            ["departure_id"] = request.DepartureId,
            ["arrival_id"] = request.ArrivalId,
            ["outbound_date"] = request.OutboundDate.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture),
            ["return_date"] = request.ReturnDate?.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture),
            ["booking_token"] = request.BookingToken,
            ["currency"] = request.Currency,
            ["hl"] = SerpApiLanguage,
            ["gl"] = SerpApiGoogleCountry,
            ["output"] = "json"
        };
        AddPassengers(parameters, request.Passengers);
        return "https://serpapi.com/search?" + string.Join("&", parameters
            .Where(parameter => !string.IsNullOrWhiteSpace(parameter.Value))
            .Select(parameter => $"{parameter.Key}={Uri.EscapeDataString(parameter.Value!)}"));
    }

    private static void AddPassengers(Dictionary<string, string?> parameters, TripPassengers passengers)
    {
        parameters["adults"] = passengers.Adults.ToString(CultureInfo.InvariantCulture);
        parameters["children"] = passengers.Children > 0 ? passengers.Children.ToString(CultureInfo.InvariantCulture) : null;
        parameters["travel_class"] = SerpApiTravelClass(passengers.Cabin);
    }

    private static string BookingFormKey(string id) => $"booking-form|{id}";

    private sealed record BookingOption(string Airline, decimal? Price, BookingForm Form);

    private const string DummyBookingOptions = """
        {"booking_options":[
          {"together":{"book_with":"Royal Air Maroc","airline":true,"price":1650,"booking_request":{"url":"https://www.google.com/travel/clk/f","post_data":"u=sample-flex"}}},
          {"together":{"book_with":"Royal Air Maroc","airline":true,"price":1480,"booking_request":{"url":"https://www.google.com/travel/clk/f","post_data":"u=sample%2Blight%3D%3D"}}},
          {"together":{"book_with":"Some Agency","price":1390,"booking_request":{"url":"https://www.google.com/travel/clk/f","post_data":"u=agency"}}},
          {"together":{"book_with":"Phone Airline","airline":true,"price":1300,"booking_phone":"+212 000"}}
        ]}
        """;
}
