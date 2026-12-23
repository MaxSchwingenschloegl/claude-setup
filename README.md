# Claude Code setup

Claude Code on Windows with one or more accounts on one shared configuration. Each account keeps
only its own login; rules, settings, plugins, history and memory are shared. A fresh machine is
set up with two clones and one script.

**What lives here:** the tools: the installer (`install.ps1`, a small one for Linux in `install.sh`), the PowerShell functions that
switch accounts (`shell/`, `scripts/`), a plugin scan (`scripts/vet-plugins.ps1`), a check of
the machine (`scripts/check-setup.ps1`) with a cleanup of stale plugin records
(`scripts/prune-plugin-installs.ps1`), guards
for secrets, searches, git commands, commits and server access (`hooks/`), a status line (`statusline/`), skill groups as plugins you
enable per project (`plugins/`) and two templates for your own configuration (`templates/`).
**What never lives here:** your configuration. Accounts, settings, rules and global skills live
in a folder of your own, ideally a private git repository, which `install.ps1` links into every
account. Logins, tokens, transcripts and memory stay on each machine.

## How it works

```
your configuration                    ~/.claude (hub, no login)         ~/.claude-<account>
  CLAUDE.md         <-symlink--------  CLAUDE.md                         CLAUDE.md     --symlink--> config
  settings.json     <-symlink--------  settings.json                     settings.json --symlink--> config
  rules/            <-junction-------  rules/            <-junction-     rules/
  commands/         <-junction-------  commands/         <-junction-     commands/
  skills/<name>     <-junction-----------------------------------------  skills/<name>
this repo
  hooks/            <-junction-------  hooks/            <-junction-     hooks/
  statusline/       <-junction-------  statusline/
                                       history.jsonl     <-symlink--     history.jsonl
                                       plugins/          <-junction-     plugins/
                                       projects/         <-junction-     projects/  (incl. memory)
                                       paste-cache/      <-junction-     paste-cache/
                                                                         .credentials.json (own login)
```

- Claude Code reads its configuration from `CLAUDE_CONFIG_DIR`. Each account is a folder
  `~/.claude-<account>`; only its login and per-account state are real files there.
- `CLAUDE.md` and `settings.json` link straight into your configuration. Claude Code saves
  `settings.json` (for `/config`, plugin switches, "always allow") by replacing the file at the
  end of one link, so a direct link survives that and the change shows up in your `git diff`.
- The user environment variable `CLAUDE_CONFIG_DIR` points to the default account, so plain
  `claude` and the VS Code extension use it. `claude-<account>` starts Claude Code with any
  account; `code-<account>`, defined for every account but the default one, opens VS Code with
  its own profile for that account.
- Every new shell checks the default account's links, and `claude-<account>` checks that
  account's, with a warning when one has turned into a plain file.
- `hooks/` and `statusline/` of this checkout are the ones every session runs, through the
  junctions, uncommitted edits included. Change them in a worktree
  (`git worktree add ../claude-setup-<topic> -b <branch> origin/main`) and keep this checkout on
  a clean `main`: a half-done guard can block every shell call in every session.

## Requirements

- Windows 10 or 11, PowerShell 5.1 or 7 (for Linux see *Linux and WSL*)
- [Git for Windows](https://git-scm.com/download/win). Its Git Bash runs the hooks and the status
  line.
- [Claude Code](https://code.claude.com/docs/en/setup), signed in or not
- **Developer Mode** (Settings > System > For developers) or an elevated PowerShell, for file
  symlinks. The installer checks this before it changes anything.
- PowerShell allowed to run scripts: `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`
- Recommended: [gitleaks](https://github.com/gitleaks/gitleaks) (`winget install Gitleaks.Gitleaks`)
  for the secret scan on every commit, and [skillspector](https://github.com/NVIDIA/skillspector)
  to scan plugins and skills before installing them (with uv; see *Vetting plugins*)

## Install

Keep both repositories outside OneDrive or another sync folder: links into a folder that a sync
client moves or replaces break. If Windows redirects your Documents folder to OneDrive, use
`C:\dev` or similar instead of `$HOME\Documents\GitHub` below.

```powershell
git clone https://github.com/MaxSchwingenschloegl/claude-setup.git $HOME\Documents\GitHub\claude-setup
cd $HOME\Documents\GitHub\claude-setup

# 1. Create your configuration from a template (the folder must not exist yet)
.\install.ps1 -ConfigDir $HOME\Documents\GitHub\claude-config -Template recommended
```

2. Edit the new folder (see the next two sections): your accounts in `accounts.json`, then read
   `CLAUDE.md`, `rules/` and `settings.json`. Make it a private git repository so it is versioned
   and travels to your next machine: `git init`, commit, and push it to a **private**
   repository of your own.
3. Install, after looking at what would change:

   ```powershell
   .\install.ps1 -DryRun
   .\install.ps1
   ```

4. Open a new PowerShell window. Accounts you were not signed in to yet: `claude-<account>`,
   then `/login`.

`install.ps1` remembers the configuration folder (user environment variable
`CLAUDE_SETUP_CONFIG`) from the moment it creates or installs one, is safe to run again at any time
and is also the repair tool when a link warning shows up. Plugins your `settings.json` enables but
this machine does not have yet are listed; scan them (*Vetting plugins*), then
`.\install.ps1 -InstallPlugins` installs the scanned ones.

### Accounts

`accounts.json` names your accounts and which one is the default:

```json
{
  "default": "work",
  "accounts": ["work", "private"],
  "marketplaces": ["../my-skills"]
}
```

- Each account is one claude.ai login (a Pro, Max, Team or Enterprise seat) with its own folder
  `~/.claude-<name>`. Names use `a-z`, `0-9` and `-`. One account is fine too.
- The **default** account is what plain `claude` and the VS Code extension use.
  `claude-<name>` starts any account, `code-<name>` opens VS Code with another one.
- Switching costs nothing: all accounts share the configuration, plugins, input history,
  transcripts and memory, so `/resume` and the memory work across them. That sharing is the
  point; if two accounts belong to clients who must not see each other's work, use two separate
  setups instead.
- `marketplaces` is optional: further plugin marketplaces of your own (see *Skill groups*).

### If you already used Claude Code on this machine

Run the dry run first and read it. The installer takes over what you had:

- your login in `~/.claude` moves to the default account, so you stay signed in there;
- `~/.claude.json` (MCP servers, trusted projects) is copied to the default account;
- your skills in `~/.claude/skills`, and the contents of `commands`, `rules`, `agents` and
  `output-styles`, move into your configuration; review them there with `git status`. When
  `~/.claude/skills` is a link (`npx skills` makes one to `~/.agents/skills`), its skills stay
  where they are and the installer names them: copy the ones you want into your configuration's
  `skills` folder after scanning them;
- transcripts, memory and input history stay in `~/.claude` and are shared from then on;
- a plain `settings.json` or `CLAUDE.md` is taken into your configuration only when it is a newer,
  changed copy of it. Your own old one is kept as `settings.json.backup-<time>` in `~/.claude`;
  copy what you want from it (permissions, model, theme) into your configuration's file.

### Linux and WSL

Inside WSL, Claude Code is an installation of its own: it does not see `~/.claude` of Windows, so
without this step it runs there without your rules and without the guards. `install.sh` links one
account, `~/.claude` itself, to the same two repositories, cloned inside Linux:

```bash
bash install.sh --config ~/GitHub/claude-config --check   # what is not right yet
bash install.sh --config ~/GitHub/claude-config
```

It looks at everything first. A file that differs from the configuration is named and left alone,
and nothing is linked until you have moved it away; a link that points elsewhere is replaced and
its old target said. It also sets `core.hooksPath` in both repositories, so that every commit is
scanned for secrets; that needs [gitleaks](https://github.com/gitleaks/gitleaks/releases) on the
`PATH`. Run it yourself rather than letting an agent do it: which git hooks run is your decision.
Several accounts, the PowerShell functions, `-Template`, the plugin scan, `check-setup.ps1` and the
uninstall exist on Windows only; on Linux copy a folder from `templates/` yourself and remove the
links by hand. Install plugins from the shell before the first session and compare them with the
folders scanned on Windows. The hooks run on Linux; under WSL the search guard also covers the
Windows profiles and synced folders below `/mnt`. Tests, on Linux: `bash scripts/install.test.sh`.

### Things to know

- **Run the installer from a plain PowerShell window,** with every Claude Code session closed. A
  session that was already running keeps using `~/.claude`, because it started without
  `CLAUDE_CONFIG_DIR`, and a `/login` in it writes the login into the hub instead of an account
  (the next install run warns about it). Open a new window before you sign in.
- **Start Claude Code in a project folder, not in your home folder.** There
  `~/.claude/settings.json` is also read as the folder's project settings, so every enabled
  plugin is installed a second time with project scope for `C:\Users\<name>` (listed in
  `~/.claude/plugins/installed_plugins.json`). Do not remove those with
  `claude plugin uninstall --scope project` from the home folder: the project settings it edits
  are that same `settings.json`, so it may switch the plugin off everywhere (not tried for an
  enabled plugin). `.\scripts\prune-plugin-installs.ps1` removes them instead, with every Claude
  Code session closed (see *Checking a machine*).
- **`claude plugin install` and `uninstall` rewrite `settings.json`** with its keys in another
  order, so your configuration can show a long `git diff` although nothing changed but the order.
  If every removed line comes back elsewhere (give or take a trailing comma),
  `git checkout -- settings.json` restores the committed file; if a value changed (a plugin
  switched on or off), commit it.
- **`/model` and `/config` write into your shared `settings.json`,** so a model picked for one
  session becomes the default of every account and, once committed, of every machine. For one
  session start `claude --model <id>` instead; `scripts\check-setup.ps1` points out such a
  change.

## Choose your configuration

| | `recommended` | `minimal` |
|---|---|---|
| Secret guard, status line | yes | yes |
| Telemetry, error reports, `/bug`, feedback survey off | yes | yes |
| Transcripts kept 90 days (default 30) | yes | yes |
| Deny rules for secret files | yes | yes |
| Commit secret scan (`block-commit-secrets.sh`) | yes | yes |
| Git guard: AI attribution, bulk staging, `--no-verify`, `git clean -x`, force pushes, commits on main, a pull request or merge in your own repositories without a filled closing check; a question before a push to main or a merge (`guard-git.sh`) | yes | – |
| `CLAUDE.md`: evidence before success claims, numbers from executed code, a closing check before handovers, pull requests and expensive runs, one heavy run at a time, language, skill vetting | yes | a header only |
| `rules/git.md`: branch first, approval before outward actions, stage by path, no `--no-verify`, no `git clean -x`, no Claude attribution | yes | – |
| No Claude attribution in commits and pull requests (`attribution`) | yes | – |
| Plugins: feature-dev, code-review, claude-md-management, frontend-design (skillspector 0 to 13, `plugins/VENDORED.md`) | yes | – |
| Global skills `grilling` and `grill-me` (an interview that stress-tests a plan) and `closing-check` (a fixed list of what a piece of work left open, checked by a second reader) | yes | – |
| A nudge for the closing check when a session offers a handover or a `/clear` (`closing-check-nudge.sh`, Stop hook) | yes | – |
| Spinner tips off, unused claude.ai skills off | yes | – |
| Bash timeouts raised to 5 minutes (default) and 20 minutes (maximum) | yes | yes |
| No Python byte-code cache written by Claude Code's processes, so a Python plugin keeps the fingerprint it was scanned with (`PYTHONDONTWRITEBYTECODE`) | yes | yes |

Neither template turns on auto mode (`permissions.defaultMode: "auto"`); Claude asks before acting
until you decide otherwise. Language, theme, model and effort are left to you: set them with
`/config` and they land in your `settings.json`.

### Plugins worth a deliberate decision

Two well-known official plugins are not in the template, because skillspector scores both 100 and
what they do goes beyond reading text. Enable them yourself if you want what they bring:

- **superpowers**: process skills for brainstorming, plans, test-driven development and
  debugging. Its session-start hook adds about 3.2 KB of instructions to every session that make
  Claude check for a matching skill before any answer. Very effective, and very insistent.
- **security-guidance**: a background security review of your edits, commits and pushes, sent to
  a model as a diff. At session start it installs the `claude-agent-sdk` package from PyPI,
  unpinned, into `~/.claude/security/` when it is missing. Best enabled per project where the
  review pays off: `claude plugin install security-guidance@claude-plugins-official --scope local`.

## Vetting plugins

A plugin runs with your permissions: its skills steer Claude, its hooks and MCP servers run code.
`scripts\vet-plugins.ps1` scans every plugin your `settings.json` enables, and every plugin
installed for all projects, with [skillspector](https://github.com/NVIDIA/skillspector) and
records the results in your configuration's `vetting.json`. Commit that file with the rest.

```powershell
.\scripts\vet-plugins.ps1                       # all of them; plugins scanned before and unchanged are skipped
.\scripts\vet-plugins.ps1 -Plugin superpowers   # only this one
.\scripts\vet-plugins.ps1 -Force                # scan again although nothing changed
```

- Each entry holds the version, a fingerprint of the plugin's files, the date, the score, the
  recommendation and the findings by severity. A plugin that is not installed yet is scanned in
  the local copy of its marketplace, before it ever runs, when the marketplace holds it as a
  folder (most official plugins); one from a remote repository is scanned after
  `claude plugin install`, which runs nothing yet, and before the next session.
- **Scan before the first session on a new machine:** `install.ps1`, then `vet-plugins.ps1`, then
  Claude Code. Claude Code can install what `settings.json` enables on its own when a session
  starts (seen in the home folder, see *Things to know*), without asking this tool; switch off
  in `settings.json` what you do not want before you start it. This is a limit of the check, not
  something it can close: `install.ps1` gates only its own `-InstallPlugins`. The `recommended`
  template still enables its four plugins, as they are official ones scoring 0 to 13
  (`plugins/VENDORED.md`); with plugins of your own, scan before you enable them.
- A score above 50, or a scan that did not cover every file, needs an exception: read every
  finding in the report the script names, and if each one is harmless, add `"approved"` (the
  date) and `"reasons"` to the plugin's entry. An approval holds only for the files it was given
  for; when they change, the next scan drops it.
- skillspector stops after 600 seconds. A large plugin (superpowers has over 200 files) needs
  more: set `$env:SKILLSPECTOR_MAX_WORKFLOW_SECONDS = 3600` before the scan. Every extra minute
  is more LLM calls against your plan.
- `install.ps1` warns about every enabled plugin without a scan, changed since its scan, or above
  50 or incomplete without an approval. `-InstallPlugins` installs only plugins whose scan
  matches what the marketplace would install.
- `vet-plugins.ps1` ends with exit code 1 when a plugin could not be scanned, or is above 50 or
  incomplete without an approval, so a script that calls it can stop there.
- Some plugins, the language servers among them, declare their servers, hooks or commands in the
  marketplace entry instead of their folder (`"strict": false`). Those fields count toward the
  fingerprint, so a change is noticed, but skillspector scans only the folder: read the entry in
  the marketplace's `.claude-plugin/marketplace.json` yourself.
- Plugins a project installs for itself (`--scope project` or `--scope local`) are checked by
  neither script; scan them by hand before you enable them there.
- Most official plugins have no version of their own and take the marketplace's commit as one,
  which changes with every marketplace update. The fingerprint does not, so an update that left a
  plugin alone needs no new scan.
- Claude Code's own files in a plugin's folder stay out of the fingerprint: its lock files
  (`.in_use/<process id>`) and its mark `.orphaned_at` (a time stamp in the top folder). Python's
  byte-code cache does not: Python checks a time-stamp `.pyc` only against its source's time stamp
  and size, never its content, and runs a `.pyc` that stands where its source would be without any
  source, so a cache left out would be code nobody scanned. A Python plugin that ran once would
  then read as changed, and an approval made on one machine would not match another, so the
  templates set `PYTHONDONTWRITEBYTECODE=1`: an import in Python started by Claude Code writes no
  cache (measured for hooks in `settings.json` and a plugin's own `hooks.json`), but still reads
  caches that exist. pip, `compileall` and `python -I` or `-E` write one anyway, so a plugin that
  installs packages into its own folder still reads as changed; Python you start yourself is not
  affected. Caches written before the setting stay, and `check-setup.ps1` points at them. Deleting
  them is safe, as Python compiles from the source again, but a scan or approval taken on a copy
  that held them then no longer matches and needs a new scan:
  `Get-ChildItem $HOME\.claude\plugins\cache -Recurse -Directory -Force -Filter __pycache__ | Remove-Item -Recurse -Force`.
  Tests: `powershell -NoProfile -File scripts\plugins.test.ps1`.

skillspector itself, and how to get scans comparable with the scores in `vetting.json` and
`plugins/VENDORED.md`:

- Install it with [uv](https://docs.astral.sh/uv/): `winget install astral-sh.uv`, then
  `uv tool install git+https://github.com/NVIDIA/skillspector.git`.
- Its semantic analysis needs an LLM. `SKILLSPECTOR_PROVIDER=claude_cli` uses your local `claude`
  CLI, without an API key; every call counts against your plan. Without a provider the three
  semantic analyzers fail with `No LLM API key configured` and only the static score is reported,
  which for one plugin meant 100 without any review of its findings. `vet-plugins.ps1` uses
  `claude_cli` unless you set another provider; for scans by hand set it for your user,
  `[Environment]::SetEnvironmentVariable('SKILLSPECTOR_PROVIDER', 'claude_cli', 'User')`, and check
  that the report's semantic analysis says completed.
- Scan installed plugins through `~/.claude/plugins`, not through an account folder: `plugins`
  there is a junction to the hub, and skillspector refuses it with `Refusing to resolve input
  with a symlinked parent`. Pass absolute paths: `Cannot determine input type` means the path
  does not exist, often a relative one taken from the wrong folder.

## Skill groups

Skills that only some projects need are plugins in `plugins/`, never global: a global skill costs
context in every session of every project. This repo is a plugin marketplace named
`claude-setup`; the installer registers it.

| Plugin   | For |
|----------|-----|
| `dev`    | codebase architecture: deepening opportunities, module design, domain model and ADRs |
| `web`    | websites: SEO, AI search, structured data, analytics, copy, conversion |
| `growth` | marketing for clients: campaigns, ads, email, sales, pricing, social |
| `design` | interface design rules for grouping and spacing, for type, and for surfaces and icons; they defer to a project's own design tokens and conventions |
| `rust-lsp` | Rust code intelligence: rust-analyzer checking into `target/rust-analyzer`, so it never waits on or blocks your builds (needs `rustup component add rust-analyzer`) |
| `csharp-solution-lsp` | C# code intelligence for a repository with worktrees or several solutions: csharp-ls loads the solution named in `.claude/csharp-ls-solution`, else the only `.sln`/`.slnx` in the project root, instead of one picked at random (needs `csharp-ls`); switch the global `csharp-lsp` off in that project |

```powershell
claude plugin install web@claude-setup --scope local     # this project, only for you
claude plugin install web@claude-setup --scope project   # this project, for everyone (own repos)
```

Plugin skills are namespaced (`/web:copywriting`), so they never shadow a project skill of the
same name. Apart from `rust-lsp` and `csharp-solution-lsp`, which only declare a language server, they are vendored
third-party skills (MIT); `plugins/VENDORED.md` lists sources,
commits and skillspector scores, including seven skills above 50 that the repository owner
accepted as false positives: decide for yourself before you enable `growth`.

Your own groups or other private marketplaces go into `accounts.json`:
`"marketplaces": ["../my-skills"]` (folders relative to the configuration, each with a
`.claude-plugin/marketplace.json`). Global skills for every session go into the configuration's
`skills/` folder, one folder per skill.

A configuration made from `recommended` has the `closing-check` skill. To add it to an older
one, copy `templates/recommended/skills/closing-check` into its `skills/` folder, scan it with
skillspector, take the closing-check lines of `templates/recommended/CLAUDE.md` ("Evidence" and
"Heavy runs") into its `CLAUDE.md` and the `PreToolUse` entry whose matcher starts with
`mcp__.*__` from `templates/recommended/settings.json` into its `settings.json` (without it,
the GitHub MCP tools pass unchecked), add its `Stop` entry for the nudge if you want it, and
run `install.ps1` again: the installer links the skill into every profile, and from then on
`guard-git.sh` asks your pull requests for the section.

## Language servers

A language-server plugin (`pyright-lsp`, `typescript-lsp`, `csharp-lsp`, `rust-lsp`, …) gives
Claude go-to-definition, references and the compiler's diagnostics after each edit. It only
declares a program, which each machine installs itself; when that program is missing, the
plugin does nothing, and Claude Code names it only when the server is to start, at the first
file of its kind a session opens ("couldn't start: its program ... wasn't found"). `install.ps1`
therefore lists every server program a newly started program would not find, for the plugins
your `settings.json` enables and for every installed one, those a project installed for itself
included. It installs none:

```powershell
npm i -g pyright typescript-language-server typescript   # pyright-lsp, typescript-lsp
rustup component add rust-analyzer                        # rust-lsp
dotnet tool install -g csharp-ls                          # csharp-lsp (current versions need the .NET 10 SDK)
```

With a Node version manager such as fnm the npm programs belong to its default Node version;
install them again after switching it. The check uses the PATH a program gets that no shell with
your profile started (the machine's and your user PATH), as VS Code started from the Start menu
gets it. fnm adds Node only in the profile (`fnm env`), so its programs are missing there, and
`install.ps1` names a server it finds only in its own window. To have them found everywhere, add
fnm's default version to your user PATH once: Win+R, `rundll32
sysdm.cpl,EditEnvironmentVariables`, in the upper (user) part select `Path`, Edit, New,
`%APPDATA%\fnm\aliases\default` (`%FNM_DIR%\aliases\default` if you moved fnm's folder), then OK
in both windows; with no `Path` in the upper part, New there, name `Path`. This window keeps the
other entries as they are and tells Windows at once. A PowerShell line through
`[Environment]::GetEnvironmentVariable` and `SetEnvironmentVariable` instead reads the user PATH
with every `%VARIABLE%` filled in and writes it back so, as a plain string. Its programs are then
found by the shims there, which take the `node.exe` beside them; plain `node` stays whichever
comes first. Then quit every VS Code window (a program that was running keeps the PATH it started
with) and start it and Claude Code again. If you only ever start Claude Code from a shell with
your profile, the warning does not apply to you.

`rust-lsp` leaves `src-tauri/binaries` out of rust-analyzer's file watching
(`files.exclude`). On Windows rust-analyzer holds one handle per folder it watches, and those
handles refuse the rename of a large bundle there, such as a Tauri sidecar build (measured in one
project: 1,035 handles on that folder without the exclude, none with it). A
`rust-analyzer.toml` in the project does not help: its `[files] exclude` left the handles in
place. Shortcut: the exclude also hides a real `src-tauri/binaries` source folder in any other
Rust project; upgrade to a per-project variant of the plugin if one ever needs it.

`csharp-lsp` starts `csharp-ls` without a solution, and csharp-ls then loads the solution with
the most projects below the project, the ones in `.claude/worktrees/` included; a worktree on a
newer branch often has more. A file of the main checkout then belongs to no loaded project and
gets no diagnostics, without an error. In such a repository use
`csharp-solution-lsp` instead and name the solution in `.claude/csharp-ls-solution` (one line, a
path relative to the project root on the first non-empty line, without a byte-order mark:
PowerShell 5.1's `Out-File` writes one, `Set-Content` does not) when the root holds more than one. A name it cannot find is reported
and the root searched instead; a project folder it cannot enter stops it. A session in a worktree
has the worktree as its project and gets its own solution; run `dotnet restore` there first, or
csharp-ls reports missing types (CS0246, CS0518) that are not there. It may also show hints the
build does not, such as CS9335 ("the pattern is redundant"), probably because it brings its own,
newer Roslyn. `install.ps1` checks the plugin's start script, not the `csharp-ls` it calls.

## Secret guard, status line, privacy

- `hooks/block-secrets.sh` is a PreToolUse hook that blocks Read, Grep, Bash and PowerShell calls
  reaching `.env` files (not the placeholders `.env.example`, `.env.sample`, `.env.template`,
  `.env.dist`, and only under exactly that name), private keys and login files. Permission deny
  rules reach shell commands only as far as `block-denied-reads.sh` (below) carries them over. A
  deny rule knows no exception, so the templates' `Read` rules list the usual names
  (`.env.local`, `.env.production`, `.env.prod`, `.env.keys`, backups, ...) instead of `.env.*`,
  which would hide the placeholders from the Read tool too. A name outside that list is still
  blocked by the hook when a call names it, but the Grep tool searching a whole folder reads it
  unless git ignores it (the hook sees the folder, not its files). The hook reads the whole
  command text, so a shell command that merely mentions such a file name (a commit message, a
  heredoc) is blocked too; write such text with the file tools. It is a guard against accidents,
  not against a determined attacker; its header lists what it does not cover. If its script
  cannot be found (this repo moved without running the installer again), Claude Code shows a hook
  error and the call goes through, so move the repo only together with a new install run. Tests:
  `bash hooks/block-secrets.test.sh`.
- `hooks/block-profile-wide-search.sh` is a PreToolUse hook that blocks a recursive search (`find`,
  `grep -r`, `rg`, `ls -R`, `du`, `tree`, `Get-ChildItem -Recurse`, the Grep and Glob tools) over
  the user profile, anything above it, or a cloud-synced folder, starting in one or above one. A
  sync client keeps most files online-only and downloads each one a search opens, so one `find ~`
  can fill the disk, and a timed-out call leaves `find.exe` running after Git Bash has ended. The
  synced folders need no configuration: on Windows the hook reads the folders every client has
  registered with the Cloud Files API (OneDrive, SharePoint libraries, Dropbox, Google Drive,
  iCloud), under WSL as well, on macOS it guards `~/Library/CloudStorage`. For a client that registers nothing, list
  a part of the folder's name in `PROFILE_SEARCH_GUARD_EXTRA` (`;`-separated) in your own
  `settings.json` `env`. It reads the command text and the registry and opens no file in the
  profile. Like the hooks below, it looks only at the program at command position, also behind
  `bash -c`, `cmd /c`, `powershell -c`, `xargs`, in backquotes and in `find -exec`; the text of a
  here-document or a message is not a command, unless a shell reads it (`bash <<'EOF'`). Tests:
  `bash hooks/block-profile-wide-search.test.sh`.
- `hooks/block-denied-reads.sh` is a PreToolUse hook for Bash and PowerShell that carries your
  `Read(...)` deny rules over to the shell commands Claude Code's own check lets through. Claude
  Code (measured with 2.1.322) already refuses `cat`, `head`, `grep`, `cp`, `ls` and the like on a
  denied path, and its Grep and Glob tools leave denied files out, but it ran a glob
  (`cat notes/*/x`), a recursive search over the folder above a denied one (`grep -r`, `rg`),
  `less`, `xargs cat`, `bash -c`, `python -c` and `powershell -Command`, and those read the file.
  The hook needs no configuration: it reads the rules from your user settings and the project's
  `.claude/settings.json` and `settings.local.json`. It never lists a folder or opens a file, so
  an online-only folder of a sync client is never downloaded: a glob is compared with the rules
  part by part instead of being expanded, and for a search it asks only whether the rule's folder
  lies straight in the searched one (one check of a fixed path), so a search two levels above a
  denied folder is not seen. It refuses only reading programs, so a project's own tool that takes
  such a path (`uv run mytool import <recording>`) still runs. A rule naming files (`.env`, `*.pem`) counts for
  paths and globs but not for searches, or `grep -r` in any repository with a `.env` would stop;
  `block-secrets.sh` guards those names. It reads names and folders, never a file's content; its
  header lists what it does not cover. Tests: `bash hooks/block-denied-reads.test.sh`.
- `hooks/guard-git.sh` is a PreToolUse hook for Bash, PowerShell and the GitHub MCP tools that
  write. It blocks git and gh commands the git rules forbid, and the same through those tools: AI
  attribution (Co-Authored-By naming Claude, Claude-Session, "Generated with Claude Code", a
  Claude author) in commit, merge, tag and note messages, pull requests, issues, comments and
  reviews, the GitHub MCP tools' texts included, also from a here-document, a message file or the
  commit whose message and author a commit takes over (`git commit -C`, `-c`, `--reuse-message`,
  `--fixup`, `--squash`); bulk staging (`git add -A`, `.`, `:/`, `-u`, the repository root, an
  exclude-only pathspec, `git commit -a`); skipped git hooks (`--no-verify`, `git commit -n`,
  setting `core.hooksPath`); `git clean` with `-x` or `-X` (also `-fdx`), which deletes ignored
  files such as `.env` with the rest, unless it is a dry run; force pushes in every form
  (`--force`, `-fu`, `--force-with-lease`, `+branch`, `--mirror`, deleting main, a long option
  also in any prefix git takes for it, such as `--force-w`), deleting a repository (`gh repo delete`, `gh api -X DELETE repos/...`, the GitHub
  MCP tool `delete_repository`), which you do yourself, and a pull request updated by rebase,
  which rewrites its pushed branch on GitHub (`gh pr update-branch --rebase`, the GraphQL
  `updatePullRequestBranch` with `REBASE`); and a commit on main: `commit`, `cherry-pick`,
  `revert`, `am`, `merge`, `pull` and `rebase` while the repository the command acts on has main
  checked out (read from its `HEAD` file, worktrees included, and followed through a `git switch`
  or `git checkout` earlier on the line; joined by `;`, `||`, `&` or a line break the switch may
  have failed, so the branch before it counts too, as it does for a command in backquotes among
  the switch's words, which runs first; in Windows PowerShell, which has no `&&`, a commit after a
  switch from main takes a call of its own), except the forms that make no commit (`--ff-only`,
  `--abort`, `--squash`, `--dry-run` and the like) and the first commit of a fresh repository;
  also a file written to main (or to no branch in an input naming an owner and a repo, which the
  REST API writes to the default branch) through the GitHub MCP tools `create_or_update_file`,
  `push_files` and `delete_file`, whose commit message it checks for an attribution too. A push to
  main (also a bare `git push` or `git push origin HEAD` from main, `--all`, `--branches`, the
  matching refspec `:` and a wildcard over the branches; not a dry run) and the merge of a pull
  request (`gh pr merge`, `gh api .../merge`, the GitHub MCP tool `merge_pull_request`) it puts to
  you as a permission question. Once the `closing-check` skill is installed, it also refuses a
  pull request in one of your own repositories (its owner is the user gh is logged in as) whose
  body holds no filled `## Closing check` section: `gh pr create` in every body form, `gh api`
  creating one (REST or GraphQL) and the MCP tool `create_pull_request`; and the merge of one
  whose body (read with `gh pr view`, the one call that reaches the network) has no filled section
  or still an item `[open with owner]`, also when gh cannot read it; a pull request Dependabot
  opened and wrote every commit of carries no such section, so only the merge question applies to
  it (a commit authored by anyone else on its branch, a merge of main too, makes it checked;
  `@dependabot rebase` keeps it Dependabot's own). Nothing inside an HTML comment counts, as
  GitHub shows none of it, so a template may keep example items in one (a `<!--` in a code block
  or on a line with a backtick stays text, which can only count more). The refusal gives the
  section's skeleton; other people's repositories and setups without the skill are not asked.
  Permission rules in `settings.json` match the start of a command only (`Bash(git push --force*)`
  misses `git -C dir push --force`); this hook does not match the command text either: it splits
  compound commands outside quotes and here-documents and looks only at the program at command
  position, so a pull request body that mentions `git add -A` passes. Tests: `bash
  hooks/guard-git.test.sh`.
- `hooks/closing-check-nudge.sh` is a Stop hook: when the session's last message offers a
  handover or a `/clear`, or says the session is done, and shows no `## Closing check`, it asks
  once for the closing check (or for "it was no such offer"); the second stop always passes.
  The recommended template registers it. Measured on local transcripts on two fresh samples of
  40 offers each, labelled by a reader who had not seen its phrases, it caught 26 and 27 of 40
  (recall 0.650 and 0.675) at a precision of 46 of 50 nudges (0.920): it misses about a third of
  the offers, and a false alarm costs one short turn. The bar first set for switching it on (a
  recall of 0.80) was missed; the repository owner switched it on regardless.
  `scripts/measure-closing-nudge.py` repeats the measurement on your own transcripts and prints
  counts only (`--show`, for the one labelling, prints the messages it names); remove the `Stop`
  entry if its nudges cost you more than they catch. It is a `Stop` hook without a matcher, and
  it uses `hooks/lib/command-segments.sh` too, but lets every stop pass without it: a nudge is no
  guard. Tests: `bash hooks/closing-check-nudge.test.sh`.
- `hooks/block-commit-secrets.sh` is a PreToolUse hook for Bash and PowerShell that scans what a
  `git commit` would take (the staged changes; with `-a` or paths also the unstaged ones; with a
  `git add` in the same command also the files it adds, with `git add -f` ignored ones too) for
  tokens and keys (GitHub, AWS, OpenAI, Anthropic, Slack, private key blocks, minisign) and
  secret assignments, in the content and in the file names, and names the file and the kind of
  secret, never the value (a secret in a file name is cut out of the path it shows). It needs no gitleaks and runs in
  every repository. Per repository, `.claude/secret-patterns.txt` adds patterns (one regular
  expression per line) and `.claude/secret-allowlist.txt` exempts paths such as test fixtures.
  Tests: `bash hooks/block-commit-secrets.test.sh`.
- `hooks/block-remote-access.sh` is a PreToolUse hook for Bash and PowerShell that blocks access
  to a server: ssh, sftp, mosh, plink and the like, scp and rsync with a remote side, PowerShell
  remoting (`Enter-PSSession`, `Invoke-Command <computer>`, `-ComputerName`, `-Session`), docker
  against another host or context, kubectl and helm with another context or kubeconfig, also
  behind `cmd /c`, `powershell -c`, `bash -c`, `xargs`, `watch` and `find -exec`. git with its
  remote, gh, curl and `ssh-keygen` stay allowed, and so does `ssh git@github.com` (also GitLab,
  Bitbucket, Azure DevOps) without a command and without `-o`, `-J` or `-F`. Deny rules in your
  configuration are stricter where they say so: with `Bash(ssh *)` denied, `ssh -T
  git@github.com` is still refused by the settings, although the hook lets it through. Tests:
  `bash hooks/block-remote-access.test.sh`.
- The three, the search guard and the read guard share `hooks/lib/command-segments.sh`, which
  splits a command line in time linear in its length (a 60 KB command takes one to two seconds in
  Git Bash). If the library is missing or broken, each of the five blocks every call it would
  check with a message
  saying so, rather than letting commands through unchecked; restore the folder (`git checkout`,
  then the installer). Register
  each for the matcher `Bash|PowerShell` in your configuration's `settings.json`, like the two
  above. That matcher covers the Monitor tool too: Claude Code hands a Monitor call to every hook
  matched on `Bash` as a Bash call with the same command (measured with Claude Code 2.1.321), so
  the shell hooks need no `Monitor` matcher. The templates register the commit secret scan and
  the read guard (both), the git guard and the closing-check nudge (`recommended`,
  which also turns attribution off). Neither registers the remote-access guard: refusing every
  server is a personal policy, so add it yourself if it is yours.
- `statusline/statusline.sh` shows the account, the model, `⦿ remote` while Remote Control is
  connected, the context fill and the five-hour and weekly limits, so you always see which
  account a session runs on and whether a phone or the web can still drive it. The mark follows
  `CLAUDE_CODE_BRIDGE_SESSION_ID`, which Claude Code sets for the length of a connection; the
  templates' `refreshInterval` of 5 seconds lets it come and go while the session is idle.
  Tests: `bash statusline/statusline.test.sh`. Claude Code can keep
  reporting a five-hour window for a plan that has none; list those plans' rate-limit tiers (as
  in each account's `.claude.json`, `oauthAccount`, e.g. `default_claude_max_20x`) in
  `STATUSLINE_NO_FIVE_HOUR`, space-separated, in your configuration's `settings.json` under
  `env`. The tier is an internal field Claude Code may rename; then the 5h part simply returns.
- What still goes to Anthropic is the conversation itself, the host name before a WebFetch and,
  while Remote Control is connected, the synced session. How long it is kept depends on your
  plan and on "Help improve Claude" at claude.ai/settings/data-privacy-controls (consumer plans:
  30 days when off, 5 years when on).
- `DISABLE_TELEMETRY` also switches off feature flags, which can make Remote Control unavailable.
  Remove it from `env` if you need Remote Control.

## Updating

`git pull` in this repo, then `.\install.ps1`, on Linux `install.sh` as above. Your configuration is untouched by updates; compare
it with `templates/` now and then for new defaults you may want.

### Checking a machine

`.\scripts\check-setup.ps1` lists what needs a look on this machine and changes nothing: links
that no longer point where `install.ps1` put them; this repo, your configuration and its
marketplaces when they are not on their default branch, behind or ahead of origin (it fetches
first; `-NoFetch` skips that), or hold uncommitted changes, such as the ones Claude Code writes
into `settings.json` itself; enabled plugins that are not installed or not scanned, and plugins
installed for all projects but not enabled. It also lists the enabled plugins and those
installed for single project folders, marking folders that are gone and your home folder. Last
come worktrees: registered ones whose folder is gone, and folders a failed `git worktree remove`
left behind ("Directory not empty" on a locked `node_modules`), in a `.claude\worktrees` or next
to the repositories when named like a worktree of one (`<repo>-<name>`). It looks for those in
the folder this repo is in, or the one given with `-ReposDir`. Run it from the checkout
`install.ps1` linked; from a worktree it checks that worktree instead and says so. Exit code 1
means something needs a look.

`.\scripts\prune-plugin-installs.ps1` removes the plugin records of project folders that are gone
and of your home folder from `~/.claude/plugins/installed_plugins.json` (`-KeepHome` keeps the
home folder's, `-DryRun` only lists). Every other record stays, the old file is kept as
`installed_plugins.json.backup-<time>`, and it refuses to write while a Claude Code session runs,
since a running session can write its own view of the file back. Close all of them first.

## Uninstall

```powershell
.\install.ps1 -Uninstall -DryRun   # shows what would change
.\install.ps1 -Uninstall
```

Every link into your configuration or this repo becomes a plain copy, and the profile block, the
two environment variables, the marketplace registrations and the commit hook go. Plain `claude`
then uses `~/.claude` again; sign in there once. The account folders keep their logins; delete
the ones you no longer need. Files the installer kept as `*.backup-*` are yours to restore.

## Licence and contributions

MIT (`LICENSE`) for this repo's own code; the vendored skills keep their own MIT licences next to
them.

Issues are welcome, for bugs and ideas, and answered when time allows. Pull requests are not
accepted: fork the repository, adapt it, and keep your fork in sync with `git pull` from here if
you like. Security problems, a way around the secret guard included, go privately through
**Security > Report a vulnerability** (`SECURITY.md`).

## Secrets

Nothing secret goes into this repo or your configuration: logins (`.credentials.json`) are
created by `/login` per account and machine; tokens and API keys belong in environment variables,
the Windows Credential Manager or a file outside the repositories. With gitleaks installed, the
pre-commit hook scans every commit in this repo, your configuration and your own marketplaces (a
repository with git hooks of its own, such as husky, keeps them and gets a warning instead);
without gitleaks it only warns. It does not run for `--no-verify`, merges, rebases and
cherry-picks, and it is found through an absolute path, so after moving this repo run
`install.ps1` (on Linux `install.sh`) again. A finding you have reviewed and judged harmless goes into `.gitleaksignore`.
