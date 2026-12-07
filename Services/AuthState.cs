using System.Text.Json;
using Microsoft.JSInterop;
using SML.Models;
using Supabase.Gotrue;

namespace SML.Services;

public class AuthState(Supabase.Client db, IJSRuntime js)
{
    private const string StoreKey = "sml-session";
    private bool _initialized;
    private bool _signedIn;
    private bool _remember = true;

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
        db.Auth.AddStateChangedListener((sender, state) =>
        {
            if (state is Supabase.Gotrue.Constants.AuthState.SignedIn or Supabase.Gotrue.Constants.AuthState.TokenRefreshed)
                _ = SaveSessionAsync();
        });
        _initialized = true;
    }

    /// <summary>Signs the user back in from the tokens saved in the browser. Call after the first render.</summary>
    public async Task<bool> RestoreAsync()
    {
        if (_signedIn) return true;
        try
        {
            var raw = await js.InvokeAsync<string?>("localStorage.getItem", StoreKey);
            _remember = !string.IsNullOrEmpty(raw);
            if (!_remember) raw = await js.InvokeAsync<string?>("sessionStorage.getItem", StoreKey);

            var parts = raw?.Split('|');
            if (parts is not { Length: 2 }) return false;

            await EnsureInitAsync();
            var session = await db.Auth.SetSession(parts[0], parts[1]);
            var user = session?.User ?? db.Auth.CurrentUser;
            if (user is null) { await ClearStoredAsync(); return false; }

            await LoadProfileAsync(user.Id, user.Email ?? "");
            await SaveSessionAsync();
            return true;
        }
        catch
        {
            await ClearStoredAsync();
            return false;
        }
    }

    private async Task SaveSessionAsync()
    {
        var s = db.Auth.CurrentSession;
        if (s?.AccessToken is null || s.RefreshToken is null) return;
        try
        {
            var (use, other) = _remember ? ("localStorage", "sessionStorage") : ("sessionStorage", "localStorage");
            await js.InvokeVoidAsync($"{use}.setItem", StoreKey, $"{s.AccessToken}|{s.RefreshToken}");
            await js.InvokeVoidAsync($"{other}.removeItem", StoreKey);
        }
        catch { /* no browser connected right now */ }
    }

    private async Task ClearStoredAsync()
    {
        try
        {
            await js.InvokeVoidAsync("localStorage.removeItem", StoreKey);
            await js.InvokeVoidAsync("sessionStorage.removeItem", StoreKey);
        }
        catch { /* no browser connected right now */ }
    }

    /// <param name="remember">true: stay signed in after closing the browser; false: only until the tab is closed.</param>
    public async Task SignInAsync(string email, string password, bool remember = true)
    {
        _remember = remember;
        await EnsureInitAsync();
        var session = await db.Auth.SignIn(email.Trim(), password);
        if (session?.User is null) throw new InvalidOperationException("Could not sign in.");
        await LoadProfileAsync(session.User.Id, email);
        await SaveSessionAsync();
    }

    public async Task SignUpAsync(string email, string password, string name, string link)
    {
        _remember = true;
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
        await SaveSessionAsync();
    }

    public async Task SignOutAsync()
    {
        try { await db.Auth.SignOut(); } catch { /* already signed out */ }
        await ClearStoredAsync();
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