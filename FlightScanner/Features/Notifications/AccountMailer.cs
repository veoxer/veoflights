using System.Net;
using System.Net.Mail;
using FlightScanner.Data;
using FlightScanner.Features.Integrations;
using FlightScanner.Features.Localization;
using Microsoft.EntityFrameworkCore;

namespace FlightScanner.Features.Notifications;

/// <summary>Sends password reset codes, the only emails the server writes.</summary>
public sealed class AccountMailer(
    IServiceScopeFactory scopeFactory,
    IConfiguration configuration,
    ILogger<AccountMailer> logger)
{
    public async Task<bool> IsConfiguredAsync(CancellationToken cancellationToken = default)
    {
        var options = await LoadOptionsAsync(cancellationToken);
        return options.SmtpHost != "" && options.FromAddress != "";
    }

    /// <summary>Does not wait for the mail server, so the response time does not reveal whether an account exists.</summary>
    public void SendResetCodeInBackground(ApplicationUser user, string code)
    {
        var culture = user.PreferredCulture;
        _ = Task.Run(async () =>
        {
            try
            {
                await SendAsync(user.Email!, UiText.T("EmailResetSubject", culture), BuildBody(culture, code));
            }
            catch (Exception ex)
            {
                logger.LogWarning(ex, "The password reset email could not be sent.");
            }
        });
    }

    private async Task SendAsync(string recipient, string subject, string html)
    {
        var options = await LoadOptionsAsync(CancellationToken.None);
        using var message = new MailMessage(options.FromAddress, recipient, subject, html) { IsBodyHtml = true };
        using var client = new SmtpClient(options.SmtpHost, options.SmtpPort) { EnableSsl = options.UseStartTls };
        if (options.UserName != "")
        {
            client.Credentials = new NetworkCredential(options.UserName, options.Password);
        }

        await client.SendMailAsync(message);
    }

    private async Task<EmailOptions> LoadOptionsAsync(CancellationToken cancellationToken)
    {
        using var scope = scopeFactory.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<ApplicationDbContext>();
        var json = await db.IntegrationSettings.AsNoTracking()
            .Where(item => item.Kind == IntegrationKind.Email)
            .Select(item => item.SettingsJson)
            .FirstOrDefaultAsync(cancellationToken);
        return EmailOptionsResolver.MergeWithConfigurationFallback(json, configuration);
    }

    private static string BuildBody(string culture, string code)
    {
        string T(string key) => WebUtility.HtmlEncode(UiText.T(key, culture));
        var (direction, align) = culture == "ar" ? ("rtl", "right") : ("ltr", "left");
        return $"""
            <!doctype html>
            <html lang="{culture}" dir="{direction}">
            <body style="margin:0;padding:24px 12px;background:#f4f5f7;font-family:Arial,'Segoe UI',sans-serif;color:#16181d;text-align:{align};">
                <div style="max-width:520px;margin:auto;background:#ffffff;border:1px solid #d9dce2;border-radius:12px;overflow:hidden;">
                    <div style="background:#16181d;color:#ffffff;padding:18px 24px;font-weight:700;border-bottom:4px solid #ffcb05;">VeoFlights</div>
                    <div style="padding:24px;font-size:16px;line-height:1.6;">
                        <h1 style="margin:0 0 12px;font-size:22px;">{T("EmailResetTitle")}</h1>
                        <p style="margin:0 0 16px;">{T("EmailResetIntro")}</p>
                        <p dir="ltr" style="margin:0 0 16px;font-size:28px;font-weight:700;letter-spacing:4px;">{code}</p>
                        <p style="margin:0;color:#5c6270;font-size:14px;">{T("EmailIgnoreNote")}</p>
                    </div>
                </div>
            </body>
            </html>
            """;
    }
}
