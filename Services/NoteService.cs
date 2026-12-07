using SML.Models;
using static Supabase.Postgrest.Constants;
using static Supabase.Realtime.PostgresChanges.PostgresChangesOptions;

namespace SML.Services;

/// <summary>All reads and writes for the wall, inbox and anonymous messages.</summary>
public class NoteService(Supabase.Client db, AuthState auth)
{
    public async Task<List<NoteRow>> LoadNotesAsync()
    {
        await auth.EnsureInitAsync();
        var res = await db.From<NoteRow>().Where(n => n.Hidden == false)
            .Order(n => n.CreatedAt, Ordering.Ascending).Limit(500).Get();
        return res.Models;
    }

    public async Task<HashSet<long>> MyNoteIdsAsync()
    {
        await auth.EnsureInitAsync();
        return (await db.From<OwnerRow>().Get()).Models.Select(o => o.NoteId).ToHashSet();
    }

    public async Task<HashSet<long>> MyLikesAsync()
    {
        await auth.EnsureInitAsync();
        return (await db.From<LikeRow>().Get()).Models.Select(l => l.NoteId).ToHashSet();
    }

    public async Task CreateNoteAsync(string to, string body, string mood, string color, int x, int y, int z, int rot)
    {
        await auth.EnsureInitAsync();
        await db.Rpc("create_note", new Dictionary<string, object>
        {
            ["p_to"] = to, ["p_body"] = body, ["p_mood"] = mood, ["p_color"] = color,
            ["p_x"] = x, ["p_y"] = y, ["p_z"] = z, ["p_rot"] = rot
        });
    }

    public async Task MoveNoteAsync(long id, int x, int y, int z)
    {
        await auth.EnsureInitAsync();
        await db.Rpc("move_note", new Dictionary<string, object> { ["p_id"] = id, ["p_x"] = x, ["p_y"] = y, ["p_z"] = z });
    }

    public async Task UpdateOwnNoteAsync(long id, string to, string body, string mood, string color)
    {
        await auth.EnsureInitAsync();
        await db.Rpc("update_own_note", new Dictionary<string, object>
        {
            ["p_id"] = id, ["p_to"] = to, ["p_body"] = body, ["p_mood"] = mood, ["p_color"] = color
        });
    }

    public async Task DeleteOwnNoteAsync(long id)
    {
        await auth.EnsureInitAsync();
        await db.Rpc("delete_own_note", new Dictionary<string, object> { ["p_id"] = id });
    }

    public async Task ToggleLikeAsync(long noteId)
    {
        await auth.EnsureInitAsync();
        await db.Rpc("toggle_like", new Dictionary<string, object> { ["p_note_id"] = noteId });
    }

    public async Task ReportAsync(long noteId, string reason = "inappropriate")
    {
        await auth.EnsureInitAsync();
        await db.Rpc("report_note", new Dictionary<string, object> { ["p_note_id"] = noteId, ["p_reason"] = reason });
    }

    // ----- private inbox -----
    public async Task<List<MailRow>> InboxAsync()
    {
        await auth.EnsureInitAsync();
        return (await db.From<MailRow>().Order(m => m.CreatedAt, Ordering.Descending).Limit(100).Get()).Models;
    }

    public async Task DeleteMailAsync(long id)
    {
        await auth.EnsureInitAsync();
        await db.From<MailRow>().Where(m => m.Id == id).Delete();
    }

    /// <summary>Blocks the sender of this message and removes their notes from the inbox.</summary>
    public async Task BlockMailAsync(long id)
    {
        await auth.EnsureInitAsync();
        await db.Rpc("block_sender", new Dictionary<string, object> { ["p_message_id"] = id });
    }

    // ----- anonymous sending (works while signed out) -----
    public async Task<string?> DisplayNameAsync(string username)
    {
        await auth.EnsureInitAsync();
        var res = await db.From<PublicProfileRow>().Where(p => p.Username == username.ToLowerInvariant()).Get();
        return res.Models.FirstOrDefault()?.DisplayName;
    }

    /// <param name="token">Random id kept in the sender's browser. Only a one-way hash is stored, so the owner can block that sender without learning who it is.</param>
    public async Task SendAnonymousAsync(string username, string body, string token)
    {
        await auth.EnsureInitAsync();
        await db.Rpc("send_anonymous_message", new Dictionary<string, object>
        {
            ["p_username"] = username, ["p_body"] = body, ["p_token"] = token
        });
    }

    // ----- realtime: new notes and inbox messages appear without refreshing -----
    /// <summary>Returns false if the live connection can't start (e.g. a network blocks websockets).</summary>
    public async Task<bool> SubscribeAsync(Func<Task> onNotesChanged, Func<Task> onInboxChanged)
    {
        try
        {
            await auth.EnsureInitAsync();
            await db.Realtime.ConnectAsync();
            await db.From<NoteRow>().On(ListenType.All, (_, _) => { _ = onNotesChanged(); });
            await db.From<MailRow>().On(ListenType.Inserts, (_, _) => { _ = onInboxChanged(); });
            return true;
        }
        catch
        {
            return false;
        }
    }
}