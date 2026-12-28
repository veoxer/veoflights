using FlightScanner.Data;
using FlightScanner.Features.Flights;
using FlightScanner.Features.Integrations;
using Microsoft.EntityFrameworkCore;
using System.Text.Json;

namespace FlightScanner.Features.Alerts;

public sealed class AlertScannerService(
    IServiceScopeFactory scopeFactory,
    ILogger<AlertScannerService> logger) : BackgroundService
{
    private static readonly JsonSerializerOptions JsonOptions = new(JsonSerializerDefaults.Web);

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        DateTimeOffset? lastScanAt = null;
        var lastLoggedIntervalMinutes = 0;

        while (!stoppingToken.IsCancellationRequested)
        {
            var interval = await GetScanIntervalAsync(stoppingToken);
            var intervalMinutes = (int)interval.TotalMinutes;
            if (lastLoggedIntervalMinutes != intervalMinutes)
            {
                lastLoggedIntervalMinutes = intervalMinutes;
                logger.LogInformation("Alert scanner interval is {IntervalMinutes} minutes.", intervalMinutes);
            }

            if (lastScanAt is null || DateTimeOffset.UtcNow - lastScanAt >= interval)
            {
                await ScanAsync(stoppingToken);
                lastScanAt = DateTimeOffset.UtcNow;
            }

            await Task.Delay(TimeSpan.FromMinutes(1), stoppingToken);
        }
    }

    private async Task<TimeSpan> GetScanIntervalAsync(CancellationToken cancellationToken)
    {
        try
        {
            using var scope = scopeFactory.CreateScope();
            var db = scope.ServiceProvider.GetRequiredService<ApplicationDbContext>();
            var setting = await db.IntegrationSettings.AsNoTracking()
                .FirstOrDefaultAsync(item => item.Kind == IntegrationKind.FlightProvider, cancellationToken);
            if (setting is null)
            {
                return TimeSpan.FromMinutes(AlertScanOptions.DefaultIntervalMinutes);
            }

            var options = JsonSerializer.Deserialize<FlightProviderOptions>(setting.SettingsJson, JsonOptions) ?? new();
            return TimeSpan.FromMinutes(AlertScanOptions.NormalizeMinutes(options.AlertScanIntervalMinutes));
        }
        catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested)
        {
            throw;
        }
        catch (Exception ex)
        {
            logger.LogWarning(ex, "Could not read alert scan interval. Falling back to {IntervalMinutes} minutes.", AlertScanOptions.DefaultIntervalMinutes);
            return TimeSpan.FromMinutes(AlertScanOptions.DefaultIntervalMinutes);
        }
    }

    private async Task ScanAsync(CancellationToken cancellationToken)
    {
        try
        {
            using var scope = scopeFactory.CreateScope();
            var db = scope.ServiceProvider.GetRequiredService<ApplicationDbContext>();
            var search = scope.ServiceProvider.GetRequiredService<IFlightSearchService>();
            var dispatcher = scope.ServiceProvider.GetRequiredService<INotificationDispatcher>();

            var alerts = await db.PriceAlerts
                .Include(alert => alert.User)
                .Where(alert => alert.IsActive)
                .ToListAsync(cancellationToken);
            alerts = alerts
                .OrderBy(alert => alert.LastCheckedAt ?? DateTimeOffset.MinValue)
                .Take(50)
                .ToList();

            foreach (var alert in alerts)
            {
                if (HasExpired(alert))
                {
                    // Past dates can never match, and checking them would keep using up searches.
                    alert.IsActive = false;
                    await db.SaveChangesAsync(cancellationToken);
                    continue;
                }

                try
                {
                    await ScanAlertAsync(alert, db, search, dispatcher, cancellationToken);
                }
                catch (FlightSearchUnavailableException ex)
                {
                    logger.LogWarning(ex, "Skipping price alert {AlertId} because flight search is unavailable.", alert.Id);
                }
                catch (Exception ex) when (!cancellationToken.IsCancellationRequested)
                {
                    logger.LogError(ex, "Price alert {AlertId} could not be scanned.", alert.Id);
                }

                // Saved per alert so one failure cannot discard the results of the others.
                await db.SaveChangesAsync(cancellationToken);
            }
        }
        catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested)
        {
        }
        catch (Exception ex)
        {
            logger.LogError(ex, "Alert scan failed.");
        }
    }

    private static async Task ScanAlertAsync(
        PriceAlert alert,
        ApplicationDbContext db,
        IFlightSearchService search,
        INotificationDispatcher dispatcher,
        CancellationToken cancellationToken)
    {
        var query = alert.ToSearchQuery();
        if (alert.FlexibleDates)
        {
            var cheapest = (await search.GetMonthCalendarAsync(query, cancellationToken)).Cheapest;
            alert.LastCheckedAt = DateTimeOffset.UtcNow;
            if (cheapest is null || !cheapest.Currency.Equals(alert.Currency, StringComparison.OrdinalIgnoreCase))
            {
                return;
            }

            alert.LastObservedPrice = cheapest.Price;
            if (!alert.Matches(cheapest.Price))
            {
                return;
            }

            // Calendar prices are estimates, so confirm the day with a live search before notifying anyone.
            query = FlightSearchService.ForCalendarDay(query, cheapest);
        }

        var best = (await search.SearchAsync(query, cancellationToken))
            .Where(offer => !offer.ResultKind.Equals("Return", StringComparison.OrdinalIgnoreCase))
            .MinBy(offer => offer.Price);
        alert.LastCheckedAt = DateTimeOffset.UtcNow;
        if (best is null)
        {
            return;
        }

        alert.LastObservedPrice = best.Price;
        var triggered = alert.Matches(best.Price);
        db.FlightScanResults.Add(new FlightScanResult
        {
            PriceAlertId = alert.Id,
            Provider = best.Provider,
            Airline = best.Airline,
            FlightNumber = best.FlightNumber,
            Price = best.Price,
            Currency = best.Currency,
            Stops = best.Stops,
            BookingUrl = best.BookingUrl,
            TriggeredAlert = triggered
        });

        if (triggered)
        {
            alert.LastMatchedAt = DateTimeOffset.UtcNow;
            await dispatcher.DispatchPriceMatchAsync(alert, best, cancellationToken);
        }
    }

    private static bool HasExpired(PriceAlert alert)
    {
        var today = DateOnly.FromDateTime(DateTime.Today);
        return alert is { FlexibleDates: true, FlexibleYear: { } year, FlexibleMonth: { } month }
            ? new DateOnly(year, month, 1).AddMonths(1) <= today
            : alert.DepartTo < today;
    }
}
