using System.Globalization;
using System.Net;
using System.Text.Json;
using FlightScanner.Features.Integrations;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Caching.Memory;

namespace FlightScanner.Features.Flights;

/// <summary>Month search: one Google Flights calendar request prices every departure day of a month.</summary>
public sealed partial class FlightSearchService
{
    public async Task<FareCalendar> GetMonthCalendarAsync(FlightSearchQuery query, CancellationToken cancellationToken = default)
    {
        if (query.FlexibleYear is not { } year || query.FlexibleMonth is not { } month || month is < 1 or > 12)
        {
            throw new ArgumentException("A month search needs a year and a month.", nameof(query));
        }

        // The weekday is only a filter on the result, so it must not cause another request.
        var cacheKey = $"calendar|{BuildSearchCacheKey(query with
        {
            DepartFrom = default,
            DepartTo = default,
            ReturnFrom = query.ReturnFrom is null ? null : default(DateOnly),
            ReturnTo = null,
            FlexibleDepartureDay = null
        })}";
        var pending = memoryCache.GetOrCreate(cacheKey, entry =>
        {
            entry.AbsoluteExpirationRelativeToNow = CalendarCacheDuration;
            return new Lazy<Task<FareCalendar>>(() => LoadMonthCalendarAsync(query, year, month));
        })!;

        FareCalendar calendar;
        try
        {
            calendar = await pending.Value.WaitAsync(cancellationToken);
        }
        catch when (pending.Value.IsFaulted)
        {
            memoryCache.Remove(cacheKey);
            throw;
        }

        if (calendar.Fares.Count == 0)
        {
            memoryCache.Remove(cacheKey);
        }

        return query.FlexibleDepartureDay is { } weekday
            ? calendar with { Fares = calendar.Fares.Where(fare => fare.DepartDate.DayOfWeek == weekday).ToList() }
            : calendar;
    }

    public async Task<IReadOnlyList<SerpApiQuota>> GetQuotaAsync(CancellationToken cancellationToken = default)
    {
        var client = httpClientFactory.CreateClient("serpapi");
        await using var db = await dbFactory.CreateDbContextAsync(cancellationToken);
        var (options, _) = await db.ReadSettingAsync<FlightProviderOptions>(IntegrationKind.FlightProvider, cancellationToken);
        return await Task.WhenAll(GetSerpApiApiKeys(options).Select(async apiKey =>
        {
            try
            {
                // The account endpoint does not count against the monthly quota.
                using var response = await client.GetAsync($"https://serpapi.com/account.json?api_key={Uri.EscapeDataString(apiKey)}", cancellationToken);
                if (!response.IsSuccessStatusCode)
                {
                    return new SerpApiQuota(KeyId(apiKey), MaskApiKey(apiKey), null, null, $"HTTP {(int)response.StatusCode}");
                }

                using var document = JsonDocument.Parse(await response.Content.ReadAsStringAsync(cancellationToken));
                return new SerpApiQuota(
                    KeyId(apiKey),
                    MaskApiKey(apiKey),
                    TryGetInt(document.RootElement, "total_searches_left", out var left) ? left : null,
                    TryGetInt(document.RootElement, "this_month_usage", out var used) ? used : null,
                    null);
            }
            catch (Exception ex) when (ex is HttpRequestException or JsonException or TaskCanceledException && !cancellationToken.IsCancellationRequested)
            {
                logger.LogWarning(ex, "Could not read the SerpApi quota for key {ApiKey}.", MaskApiKey(apiKey));
                return new SerpApiQuota(KeyId(apiKey), MaskApiKey(apiKey), null, null, ex.GetType().Name);
            }
        }));
    }

    private async Task<FareCalendar> LoadMonthCalendarAsync(FlightSearchQuery query, int year, int month)
    {
        var today = DateOnly.FromDateTime(DateTime.Today);
        var first = new DateOnly(year, month, 1);
        var last = first.AddMonths(1).AddDays(-1);
        if (last < today)
        {
            return new FareCalendar(year, month, [], "None", false, DateTimeOffset.UtcNow);
        }

        first = first < today ? today : first;
        var stayDays = query.ReturnFrom is null ? (int?)null : Math.Clamp(query.FlexibleStayDays ?? 7, 1, 60);

        if (UseDummyFlightData())
        {
            return BuildDummyCalendar(query, first, last, stayDays);
        }

        var apiKeys = await LoadSerpApiKeysAsync(CancellationToken.None);
        FlightSearchUnavailableException? failure = null;
        if (apiKeys.Count == 0)
        {
            failure = new FlightSearchUnavailableException(FlightSearchFailureReason.NotConfigured, "No SerpApi key is configured.");
        }
        else
        {
            var origin = await ResolveSerpApiLocationIdAsync(query.OriginType, query.Origin, CancellationToken.None);
            var destination = await ResolveSerpApiLocationIdAsync(query.DestinationType, query.Destination, CancellationToken.None);
            if (!string.IsNullOrWhiteSpace(origin) && !string.IsNullOrWhiteSpace(destination) &&
                !origin.Equals(destination, StringComparison.OrdinalIgnoreCase))
            {
                try
                {
                    using var document = await SendSerpApiAsync(
                        apiKeys,
                        apiKey => BuildSerpApiCalendarUrl(query, apiKey, origin, destination, first, last, stayDays),
                        CancellationToken.None);
                    var fares = ParseSerpApiCalendar(document.RootElement, query.Currency, first, last);
                    if (fares.Count > 0)
                    {
                        return new FareCalendar(year, month, fares, "Google Flights", false, DateTimeOffset.UtcNow);
                    }
                }
                catch (FlightSearchUnavailableException ex)
                {
                    failure = ex;
                }
            }
        }

        // Free fallback: fares other travellers recently saw. Only airport codes are certain to be IATA codes.
        if (query.OriginType == LocationType.Airport && query.DestinationType == LocationType.Airport &&
            query.Cabin == CabinClass.Economy && stayDays is null or <= 60)
        {
            var observed = await travelpayouts.SearchMonthAsync(query.Origin, query.Destination, year, month, stayDays, null, query.Currency);
            var maxStops = query.DirectOnly ? 0 : query.MaxStops ?? int.MaxValue;
            var fares = MarkLowFares(observed.Candidates
                .Where(candidate => candidate.DepartureDate >= first && candidate.Stops <= maxStops)
                .Select(candidate => new CalendarFare(candidate.DepartureDate, candidate.ReturnDate, candidate.Price, candidate.Currency, false)));
            if (fares.Count > 0)
            {
                return new FareCalendar(year, month, fares, "Travelpayouts", true, DateTimeOffset.UtcNow);
            }
        }

        return failure is null
            ? new FareCalendar(year, month, [], "Google Flights", false, DateTimeOffset.UtcNow)
            : throw failure;
    }

    /// <summary>
    /// Sends one request, moving to the next key only for problems another key can solve. An invalid request or an
    /// empty result would fail the same way with every key, so those stop here instead of using up more searches.
    /// </summary>
    private async Task<JsonDocument> SendSerpApiAsync(IReadOnlyList<string> apiKeys, Func<string, string> buildUrl, CancellationToken cancellationToken)
    {
        var client = httpClientFactory.CreateClient("serpapi");
        foreach (var apiKey in OrderSerpApiApiKeys(apiKeys))
        {
            try
            {
                using var response = await client.GetAsync(buildUrl(apiKey), cancellationToken);
                var body = await response.Content.ReadAsStringAsync(cancellationToken);
                if (response.StatusCode == HttpStatusCode.BadRequest)
                {
                    logger.LogWarning("SerpApi rejected the request: {Error}", ReadSerpApiError(body));
                    break;
                }

                if (!response.IsSuccessStatusCode)
                {
                    logger.LogWarning("SerpApi returned {StatusCode} for key {ApiKey}. Trying the next key if available.", response.StatusCode, MaskApiKey(apiKey));
                    continue;
                }

                var document = JsonDocument.Parse(body);
                var error = ReadString(document.RootElement, "error");
                if (error is null || error.Contains("returned any results", StringComparison.OrdinalIgnoreCase))
                {
                    return document;
                }

                document.Dispose();
                logger.LogWarning("SerpApi returned an error for key {ApiKey}: {Error}. Trying the next key if available.", MaskApiKey(apiKey), error);
            }
            catch (Exception ex) when (!cancellationToken.IsCancellationRequested)
            {
                logger.LogWarning(ex, "SerpApi request failed for key {ApiKey}. Trying the next key if available.", MaskApiKey(apiKey));
            }
        }

        throw new FlightSearchUnavailableException(FlightSearchFailureReason.ProviderError, "SerpApi could not complete the search with any configured key.");
    }

    private static string? ReadSerpApiError(string body)
    {
        try
        {
            using var document = JsonDocument.Parse(body);
            return ReadString(document.RootElement, "error");
        }
        catch (JsonException)
        {
            return null;
        }
    }

    private async Task<IReadOnlyList<string>> LoadSerpApiKeysAsync(CancellationToken cancellationToken)
    {
        await using var db = await dbFactory.CreateDbContextAsync(cancellationToken);
        var setting = await db.IntegrationSettings.AsNoTracking()
            .FirstOrDefaultAsync(item => item.Kind == IntegrationKind.FlightProvider && item.Enabled, cancellationToken);
        return setting is null || string.IsNullOrWhiteSpace(setting.SettingsJson)
            ? []
            : GetSerpApiApiKeys(JsonSerializer.Deserialize<FlightProviderOptions>(setting.SettingsJson, JsonOptions()) ?? new());
    }

    private static string BuildSerpApiCalendarUrl(FlightSearchQuery query, string apiKey, string origin, string destination, DateOnly first, DateOnly last, int? stayDays)
    {
        var parameters = new Dictionary<string, string?>
        {
            ["engine"] = "google_flights_calendar",
            ["api_key"] = apiKey,
            ["departure_id"] = origin,
            ["arrival_id"] = destination,
            ["type"] = stayDays is null ? "2" : "1",
            ["date_range_start"] = first.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture),
            ["date_range_end"] = last.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture),
            ["round_trip_days"] = stayDays?.ToString(CultureInfo.InvariantCulture),
            ["travel_class"] = SerpApiTravelClass(query.Cabin),
            ["adults"] = query.Adults.ToString(CultureInfo.InvariantCulture),
            ["children"] = query.Children > 0 ? query.Children.ToString(CultureInfo.InvariantCulture) : null,
            ["infants_on_lap"] = query.Infants > 0 ? query.Infants.ToString(CultureInfo.InvariantCulture) : null,
            ["stops"] = SerpApiStops(query) is > 0 and var stops ? stops.ToString(CultureInfo.InvariantCulture) : null,
            ["outbound_times"] = BuildSerpApiTimeRange(query.OutboundTimeFromHour, query.OutboundTimeToHour),
            ["return_times"] = stayDays is null ? null : BuildSerpApiTimeRange(query.ReturnTimeFromHour, query.ReturnTimeToHour),
            ["currency"] = query.Currency,
            ["hl"] = SerpApiLanguage,
            ["gl"] = SerpApiGoogleCountry
        };

        return "https://serpapi.com/search?" + string.Join("&", parameters
            .Where(parameter => !string.IsNullOrWhiteSpace(parameter.Value))
            .Select(parameter => $"{parameter.Key}={Uri.EscapeDataString(parameter.Value!)}"));
    }

    private static IReadOnlyList<CalendarFare> ParseSerpApiCalendar(JsonElement root, string currency, DateOnly first, DateOnly last)
    {
        if (!root.TryGetProperty("prices", out var prices) || prices.ValueKind != JsonValueKind.Array)
        {
            return [];
        }

        var fares = new List<CalendarFare>();
        foreach (var item in prices.EnumerateArray())
        {
            if (TryReadDate(item, "outbound_date") is { } departure && departure >= first && departure <= last &&
                TryGetDecimal(item, "price", out var price) && price > 0)
            {
                fares.Add(new CalendarFare(departure, TryReadDate(item, "return_date"), price, currency, false));
            }
        }

        return MarkLowFares(fares);
    }

    private static DateOnly? TryReadDate(JsonElement element, string property) =>
        DateOnly.TryParseExact(ReadString(element, property), "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var date)
            ? date
            : null;

    /// <summary>Keeps the cheapest fare per day and flags those within 10% of the month's lowest.</summary>
    private static IReadOnlyList<CalendarFare> MarkLowFares(IEnumerable<CalendarFare> fares)
    {
        var daily = fares
            .GroupBy(fare => fare.DepartDate)
            .Select(day => day.MinBy(fare => fare.Price)!)
            .OrderBy(fare => fare.DepartDate)
            .ToList();
        if (daily.Count == 0)
        {
            return daily;
        }

        var threshold = daily.Min(fare => fare.Price) * 1.10m;
        return daily.Select(fare => fare with { IsLow = fare.Price <= threshold }).ToList();
    }

    private static FareCalendar BuildDummyCalendar(FlightSearchQuery query, DateOnly first, DateOnly last, int? stayDays)
    {
        var fares = Enumerable.Range(0, last.DayNumber - first.DayNumber + 1)
            .Select(first.AddDays)
            .Select(date => new CalendarFare(
                date,
                stayDays is { } days ? date.AddDays(days) : null,
                1180 + (date.Day * 137 % 620) + (date.DayOfWeek is DayOfWeek.Friday or DayOfWeek.Saturday or DayOfWeek.Sunday ? 420 : 0),
                query.Currency,
                false));
        return new FareCalendar(first.Year, first.Month, MarkLowFares(fares), "Dummy flights", false, DateTimeOffset.UtcNow);
    }
}
