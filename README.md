
# SML. — Say it. Stay unknown.

An anonymous messaging web app with a handwritten notebook look. Every user gets a personal link for receiving anonymous notes, plus a shared **public wall** where anyone can stick a message for someone, with a mood and a color.

Built with **C#**, **Blazor** (.NET, server interactivity) and **Tailwind CSS**.

> **Status:** working prototype backed by Supabase (auth, notes, inbox, realtime). See [Roadmap](#roadmap).

## Features

**Landing page**

- Notebook-style hero with a live inbox preview and animated headline
- Navbar that slides away while scrolling down and returns when scrolling up
- How it works, safety, and call-to-action sections

**Sign in / Register**

- Two-page notebook form; the page flips when you switch between Sign in and Register
- The book closes with an animation and opens the dashboard after submitting

**Public wall (dashboard)**

- Draggable sticky notes that can be stacked on top of each other
- Pan the wall by dragging the board, and zoom in and out
- Mood filters (happy, grateful, crush, hype, hopeful)
- Search by name with a match counter (`1/3`); Enter or the arrows glide to each match
- Add-note form with name, message, mood and color
- Like and report buttons on every note
- Personal link panel with a copy button
- Private inbox panel: reply publicly, delete, or block
- Log out button

## Tech stack

| Part                   | Choice                                                      |
| ---------------------- | ----------------------------------------------------------- |
| Language and framework | C#, Blazor Web App (interactive server)                     |
| Styling                | Tailwind CSS v4 (standalone CLI, no Node.js needed)         |
| Font                   | Caveat (Google Fonts)                                       |
| Interactivity          | Small JavaScript modules loaded through Blazor JS interop   |
| Backend                | Supabase (Auth, Postgres with row level security, Realtime) |

## Getting started

### Prerequisites

- [.NET SDK](https://dotnet.microsoft.com/download) (latest LTS)
- [VS Code](https://code.visualstudio.com/) with the **C# Dev Kit** and **Tailwind CSS IntelliSense** extensions
- The [Tailwind standalone CLI](https://github.com/tailwindlabs/tailwindcss/releases/latest): download the file for your system and save it as `tools/tailwindcss.exe` (Windows) or `tools/tailwindcss` (macOS/Linux)

### Setup

```bash
git clone <your-repo-url>
cd SML
dotnet dev-certs https --trust
```

### Supabase setup

1. Create a project at [supabase.com](https://supabase.com).
2. In **Authentication, Providers, Email**, turn off **Confirm email** while developing.
3. Open **SQL Editor**, paste the whole of `supabase/schema.sql`, and run it.
4. Copy your **Project URL** and **publishable key** from **Settings, API Keys**.
5. Store them as user secrets, so they never go into git:

```bash
dotnet add package Supabase
dotnet user-secrets init
dotnet user-secrets set "Supabase:Url" "https://<your-project>.supabase.co"
dotnet user-secrets set "Supabase:Key" "sb_publishable_..."
```

Never put the **secret** key (`sb_secret_...`) in this app.

Register the services in `Program.cs`:

```csharp
builder.Services.AddScoped(sp =>
{
    var cfg = sp.GetRequiredService<IConfiguration>();
    return new Supabase.Client(
        cfg["Supabase:Url"] ?? throw new InvalidOperationException("Missing Supabase:Url"),
        cfg["Supabase:Key"] ?? throw new InvalidOperationException("Missing Supabase:Key"),
        new Supabase.SupabaseOptions { AutoRefreshToken = true, AutoConnectRealtime = true });
});
builder.Services.AddScoped<SML.Services.AuthState>();
builder.Services.AddScoped<SML.Services.NoteService>();
```

### Run

Open two terminals in the project folder.

**Terminal 1: Tailwind (rebuilds the CSS when you save)**

```bash
.\tools\tailwindcss.exe -i .\Styles\app.css -o .\wwwroot\css\tailwind.css --watch
```

**Terminal 2: the app**

```bash
dotnet watch run
```

Open the link printed in the terminal (for example `https://localhost:7123`).

In VS Code you can run both at once: press `Ctrl+Shift+P`, choose **Tasks: Run Task**, then pick **dev**.

### Try it

1. Click **Sign in** (or **Create my SML link**) on the landing page.
2. Enter any email and password. There is no real check yet.
3. You land on the public wall. Drag a note, search for `M.`, and press Enter.

## Project structure

```
SML/
├── Program.cs                      # app startup, Supabase client, service registration
├── SML.csproj
├── appsettings.json                # no secrets here (keys live in user secrets / env vars)
├── appsettings.Development.json
├── Dockerfile                      # builds the Tailwind CSS, publishes, runs the app
├── .dockerignore
├── Properties/
│   └── launchSettings.json
├── Models/
│   └── Rows.cs                     # Supabase table models (notes, inbox, profiles, reports, banned words)
├── Services/
│   ├── AuthState.cs                # sign in / sign up / sign out, keeps the session after refresh
│   ├── NoteService.cs              # wall, inbox, anonymous messages, block, realtime
│   └── AdminService.cs             # admin reads and actions (reports, hide, remove, banned words)
├── supabase/
│   ├── schema.sql                  # tables, security policies, functions (run first)
│   ├── moderation.sql              # blocking, banned words, admin actions, rate limits
│   ├── own_notes.sql               # edit and delete your own wall notes
│   └── banned_words_seed.sql       # optional starter list of banned words
├── Styles/
│   └── app.css                     # Tailwind input: theme, components, animations
├── Components/
│   ├── App.razor                   # root document, fonts, favicon, stylesheet link
│   ├── Routes.razor                # router
│   ├── _Imports.razor
│   ├── Layout/
│   │   ├── MainLayout.razor
│   │   ├── ReconnectModal.razor    # shown when the server connection drops
│   │   ├── ReconnectModal.razor.css
│   │   └── ReconnectModal.razor.js
│   ├── Landing/
│   │   ├── LandingNav.razor        # navbar
│   │   ├── AuthPanel.razor         # sign in / register notebook
│   │   ├── Reveal.razor
│   │   └── Arrow.razor
│   └── Pages/
│       ├── Home.razor              # landing page ("/")
│       ├── Send.razor              # anonymous send page ("/u/<username>")
│       ├── Wall.razor              # dashboard ("/wall")
│       ├── Admin.razor             # admin dashboard ("/admin")
│       ├── NotFound.razor
│       └── Error.razor
└── wwwroot/
    ├── favicon.svg                 # logo icon (modern browsers)
    ├── favicon.png                 # logo icon (fallback)
    ├── apple-touch-icon.png        # logo icon for iPhone / iPad home screens
    ├── css/tailwind.css            # generated by Tailwind, not committed
    └── js/
        ├── nav.js                  # hide/show navbar on scroll
        ├── reveal.js               # empty stub kept for Home.razor
        └── wall.js                 # drag, pan, glide-to-note
```

Not committed: `tools/` (the Tailwind CLI) and `wwwroot/css/tailwind.css` (generated).

`Styles/app.css` is the file you edit. `wwwroot/css/tailwind.css` is generated from it, so never edit that one.

## Troubleshooting

| Problem                                          | Fix                                                                                                          |
| ------------------------------------------------ | ------------------------------------------------------------------------------------------------------------ |
| Page has no styling                              | The Tailwind watcher isn't running. Start Terminal 1 first, then hard refresh with `Ctrl+Shift+R`.         |
| Changes to `app.css` don't show                | Check that `App.razor` links `css/tailwind.css`, and not a different `app.css`.                        |
| Buttons do nothing                               | Open the browser console (`F12`). A missing file in `wwwroot/js` or a startup error usually causes this. |
| App crashes on start with an `AuthState` error | Add the `AddScoped<SML.Services.AuthState>()` line to `Program.cs`.                                      |
| Signed out after refreshing                      | Expected for now. The session is not stored in the browser yet.                                              |
| "Missing Supabase:Url" on start                  | Run the `dotnet user-secrets set` commands above.                                                          |
| Sign-up says "check your email"                  | Turn off **Confirm email** in Supabase (the app now signs you in automatically after registering).     |

## Roadmap

- [ ] Real authentication with Supabase Auth
- [ ] Save notes, likes and inbox messages in Supabase (Postgres)
- [ ] Realtime updates so new notes appear without refreshing
- [ ] Anonymous send page at `/u/<username>`
- [ ] Keep the session after a browser refresh
- [ ] Block anonymous senders
- [ ] Reporting and an admin moderation dashboard
- [ ] Spam limits and banned-content management
- [ ] Row-level security with role-based access

## Moderation update

After running `supabase/schema.sql`, run `supabase/moderation.sql` once in the SQL Editor. It adds sender blocking, banned words, admin actions, one report per user, auto-hide at 3 open reports, and rate limits for likes, reports and senders.

To use the admin dashboard, make your account an admin (see the bottom of `schema.sql`), sign in, and click **Admin** in the wall's top bar (page: `/admin`).

Optional: run `supabase/banned_words_seed.sql` for a starter list of banned words. Edit the list any time from the Admin page.

Also run `supabase/own_notes.sql` once (after `moderation.sql`) so people can edit and delete their own wall notes.
