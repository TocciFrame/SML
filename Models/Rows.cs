using Supabase.Postgrest.Attributes;
using Supabase.Postgrest.Models;

namespace SML.Models;

[Table("notes")]
public class NoteRow : BaseModel
{
    [PrimaryKey("id", false)] public long Id { get; set; }
    [Column("to_name")] public string ToName { get; set; } = "";
    [Column("body")] public string Body { get; set; } = "";
    [Column("mood")] public string Mood { get; set; } = "";
    [Column("color")] public string Color { get; set; } = "#ffe680";
    [Column("x")] public int X { get; set; }
    [Column("y")] public int Y { get; set; }
    [Column("z")] public int Z { get; set; }
    [Column("rot")] public int Rot { get; set; }
    [Column("likes")] public int Likes { get; set; }
    [Column("hidden")] public bool Hidden { get; set; }
    [Column("created_at")] public DateTime CreatedAt { get; set; }
}

[Table("profiles")]
public class ProfileRow : BaseModel
{
    [PrimaryKey("id", false)] public string Id { get; set; } = "";
    [Column("username")] public string Username { get; set; } = "";
    [Column("display_name")] public string DisplayName { get; set; } = "";
    [Column("role")] public string Role { get; set; } = "user";
}

[Table("public_profiles")]
public class PublicProfileRow : BaseModel
{
    [Column("username")] public string Username { get; set; } = "";
    [Column("display_name")] public string DisplayName { get; set; } = "";
}

[Table("note_owners")]
public class OwnerRow : BaseModel
{
    [PrimaryKey("note_id", false)] public long NoteId { get; set; }
}

[Table("note_likes")]
public class LikeRow : BaseModel
{
    [PrimaryKey("note_id", false)] public long NoteId { get; set; }
}

[Table("inbox_messages")]
public class MailRow : BaseModel
{
    [PrimaryKey("id", false)] public long Id { get; set; }
    [Column("body")] public string Body { get; set; } = "";
    [Column("created_at")] public DateTime CreatedAt { get; set; }
}

[Table("reports")]
public class ReportRow : BaseModel
{
    [PrimaryKey("id", false)] public long Id { get; set; }
    [Column("note_id")] public long NoteId { get; set; }
    [Column("reason")] public string Reason { get; set; } = "";
    [Column("status")] public string Status { get; set; } = "open";
    [Column("created_at")] public DateTime CreatedAt { get; set; }
}

[Table("banned_words")]
public class BannedWordRow : BaseModel
{
    [PrimaryKey("word", false)] public string Word { get; set; } = "";
}