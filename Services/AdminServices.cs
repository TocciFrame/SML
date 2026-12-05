using SML.Models;
using static Supabase.Postgrest.Constants;

namespace SML.Services;

/// <summary>Admin-only reads and actions. Every action is checked again in the database (is_admin).</summary>
public class AdminService(Supabase.Client db, AuthState auth)
{
    public async Task<List<ReportRow>> OpenReportsAsync()
    {
        await auth.EnsureInitAsync();
        return (await db.From<ReportRow>().Where(r => r.Status == "open")
            .Order(r => r.CreatedAt, Ordering.Descending).Limit(300).Get()).Models;
    }

    /// <summary>Every note, including hidden ones (admins are allowed to see them).</summary>
    public async Task<List<NoteRow>> AllNotesAsync()
    {
        await auth.EnsureInitAsync();
        return (await db.From<NoteRow>().Order(n => n.CreatedAt, Ordering.Descending).Limit(1000).Get()).Models;
    }

    public async Task<List<string>> BannedWordsAsync()
    {
        await auth.EnsureInitAsync();
        return (await db.From<BannedWordRow>().Get()).Models.Select(b => b.Word).OrderBy(w => w).ToList();
    }

    public async Task SetHiddenAsync(long noteId, bool hidden)
    {
        await auth.EnsureInitAsync();
        await db.Rpc("admin_set_note_hidden", new Dictionary<string, object> { ["p_id"] = noteId, ["p_hidden"] = hidden });
    }

    public async Task DeleteNoteAsync(long noteId)
    {
        await auth.EnsureInitAsync();
        await db.Rpc("admin_delete_note", new Dictionary<string, object> { ["p_id"] = noteId });
    }

    public async Task DismissReportsAsync(long noteId)
    {
        await auth.EnsureInitAsync();
        await db.Rpc("admin_resolve_reports", new Dictionary<string, object> { ["p_note_id"] = noteId });
    }

    public async Task AddBannedWordAsync(string word)
    {
        await auth.EnsureInitAsync();
        await db.Rpc("admin_add_banned_word", new Dictionary<string, object> { ["p_word"] = word });
    }

    public async Task RemoveBannedWordAsync(string word)
    {
        await auth.EnsureInitAsync();
        await db.Rpc("admin_remove_banned_word", new Dictionary<string, object> { ["p_word"] = word });
    }
}