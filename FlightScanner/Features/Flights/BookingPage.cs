using System.Globalization;
using System.Net;
using System.Text;
using FlightScanner.Features.Localization;

namespace FlightScanner.Features.Flights;

/// <summary>
/// Opens an airline's website from the app. Google only accepts a posted form, which a link cannot send, so this small
/// page sends it from the browser. The random id is the only secret, and it stops working after twenty minutes.
/// </summary>
public static class BookingPage
{
    public static void MapBookingPage(this IEndpointRouteBuilder app) => app.MapGet("/book/{id}", (string id, IFlightSearchService search, HttpContext context) =>
    {
        context.Response.Headers.CacheControl = "no-store";
        context.Response.Headers["Referrer-Policy"] = "no-referrer";
        var form = search.GetBookingForm(id);
        return Results.Content(Render(form), "text/html", Encoding.UTF8, form is null ? StatusCodes.Status404NotFound : StatusCodes.Status200OK);
    });

    private static string Render(BookingForm? form)
    {
        var language = CultureInfo.CurrentUICulture.TwoLetterISOLanguageName;
        var content = form is null
            ? $"<p>{Encode(UiText.T("BookingExpired"))}</p>"
            : $"""
              <p>{Encode(UiText.T("BookingOpening"))}</p>
              <form method="post" action="{Encode(form.Url)}">{string.Concat(form.Fields.Select(field => $"<input type=\"hidden\" name=\"{Encode(field.Key)}\" value=\"{Encode(field.Value)}\">"))}<button>{Encode(UiText.T("BookingContinue"))}</button></form>
              <script>document.forms[0].submit()</script>
              """;
        return $$"""
            <!doctype html>
            <html lang="{{language}}" dir="{{(language == "ar" ? "rtl" : "ltr")}}">
            <head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="robots" content="noindex"><title>VeoFlights</title>
            <style>body{margin:0;min-height:100vh;display:grid;place-content:center;justify-items:center;gap:16px;padding:24px;box-sizing:border-box;text-align:center;background:#16181d;color:#fff;font:17px/1.5 system-ui,sans-serif}button{font:600 16px system-ui,sans-serif;padding:14px 28px;border:0;border-radius:8px;background:#ffcb05;color:#16181d}</style></head>
            <body>{{content}}</body>
            </html>
            """;
    }

    private static string Encode(string value) => WebUtility.HtmlEncode(value);
}
