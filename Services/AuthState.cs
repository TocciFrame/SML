namespace SML.Services;

/// <summary>
/// Remembers who is signed in for the current browser session (one per Blazor circuit).
/// This is a front-end placeholder: replace SignIn/SignOut with real calls (e.g. Supabase Auth) later.
/// Refreshing the browser tab signs you out, because nothing is stored on disk.
/// </summary>
public class AuthState
{
    public bool IsSignedIn { get; private set; }
    public string Name { get; private set; } = "";
    public string Email { get; private set; } = "";
    public string Link { get; private set; } = "";

    public void SignIn(string email, string? name = null, string? link = null)
    {
        Email = email.Trim();
        Name = string.IsNullOrWhiteSpace(name) ? Email.Split('@')[0] : name.Trim();
        Link = Slug(string.IsNullOrWhiteSpace(link) ? Name : link);
        IsSignedIn = true;
    }
    
    public void SignOut()
    {
        IsSignedIn = false;
        Name = Email = Link = "";
    }

    private static string Slug(string value)
    {
        var chars = value.Trim().ToLowerInvariant()
            .Select(c => char.IsLetterOrDigit(c) ? c : '-').ToArray();
        var slug = new string(chars).Trim('-');
        return slug.Length == 0 ? "me" : slug;
    }
}