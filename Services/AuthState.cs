using System.Text.Json;
using SML.Models;
using Supabase.Gotrue;

namespace SML.Services;

/// <summary>
/// Signed-in user for the current browser session (one per Blazor circuit),
/// backed by Supabase Auth. Refreshing the browser tab signs you out (the session is not stored yet).
/// </summary>
public class AuthState(Supabase.Client db)
{
    private bool _initialized;
    private bool _signedIn;

    public bool IsSignedIn => _signedIn;
    public string Name { get; private set; } = "";
    public string Email { get; private set; } = "";
    public string Link { get; private set; } = "";
    public string Role { get; private set; } = "user";
    public bool IsAdmin => Role == "admin";

    /// <summary>Connects the Supabase client once. Safe to call many times.</summary>
    public async Task EnsureInitAsync()
    {
        if (_initialized) return;
        await db.InitializeAsync();
        _initialized = true;
    }

    public async Task SignInAsync(string email, string password)
    {
        await EnsureInitAsync();
        var session = await db.Auth.SignIn(email.Trim(), password);
        if (session?.User is null) throw new InvalidOperationException("Could not sign in.");
        await LoadProfileAsync(session.User.Id, email);
    }

    public async Task SignUpAsync(string email, string password, string name, string link)
    {
        var username = Slug(link);
        if (username.Length is < 3 or > 30)
            throw new InvalidOperationException("Your link needs 3 to 30 letters, numbers or hyphens.");
        if (string.IsNullOrWhiteSpace(name))
            throw new InvalidOperationException("Please add your name.");

        await EnsureInitAsync();
        var session = await db.Auth.SignUp(email.Trim(), password, new SignUpOptions
        {
            Data = new Dictionary<string, object> { ["username"] = username, ["display_name"] = name.Trim() }
        });

        if (session?.User is null)
            throw new InvalidOperationException("Could not create the account.");

        // Email confirmation is disabled: if Supabase did not return a session on sign-up, sign in right away.
        if (string.IsNullOrEmpty(session.AccessToken))
        {
            session = await db.Auth.SignIn(email.Trim(), password);
            if (session?.User is null)
                throw new InvalidOperationException("Account created, but we could not sign you in. Turn off \"Confirm email\" in Supabase (Authentication > Providers > Email).");
        }

        await LoadProfileAsync(session.User.Id, email);
    }

    public async Task SignOutAsync()
    {
        try { await db.Auth.SignOut(); } catch { /* already signed out */ }
        _signedIn = false;
        Name = Email = Link = "";
        Role = "user";
    }

    private async Task LoadProfileAsync(string? userId, string email)
    {
        Email = email.Trim();
        var profile = userId is null ? null : await db.From<ProfileRow>().Where(p => p.Id == userId).Single();
        Name = profile?.DisplayName ?? Email.Split('@')[0];
        Link = profile?.Username ?? Slug(Name);
        Role = profile?.Role ?? "user";
        _signedIn = true;
    }

    public static string Slug(string value)
    {
        var chars = value.Trim().ToLowerInvariant().Select(c => char.IsAsciiLetterOrDigit(c) ? c : '-').ToArray();
        return new string(chars).Trim('-');
    }

    /// <summary>Turns a Supabase error into a short message people can read.</summary>
    public static string Friendly(Exception ex)
    {
        var text = ex.Message;
        try
        {
            using var doc = JsonDocument.Parse(text);
            foreach (var key in new[] { "msg", "message", "error_description", "error" })
                if (doc.RootElement.TryGetProperty(key, out var v) && v.ValueKind == JsonValueKind.String)
                    return v.GetString()!;
        }
        catch (JsonException) { /* not JSON: use the plain text */ }
        return text.Length > 160 ? "Something went wrong. Please try again." : text;
    }
}