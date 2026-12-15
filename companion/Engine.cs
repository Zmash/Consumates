// Everything the companion does, without a window: finds the game, updates the add-ons, checks what they need, sims.
// Plain C# 5, so that the compiler every Windows has can build it.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Net;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Web.Script.Serialization;
using Microsoft.Win32;

class ManagedAddOn {
    public string Name, Repo;
    public bool Private;
    // live state
    public string Problem;
    public bool NeedsLogin;
    public int Percent = -1;
}

class Need {
    public string Folder, Title, Why, Url;
    public bool Installed;
}

class SimResult {
    public string Name, Spec, Dps;
    public DateTime? At;
    public int Level;
}

class Engine {
    public const string SimVersion = "1.0.63";
    const string SimHash = "24f615553290b3fc6bc6f78f8846067cbc7cc14cc903ebafaedb8d24bb1d144e";
    const string SimUrl = "https://github.com/wowsims/forever/releases/download/v" + SimVersion + "/wowsimcli_windows_amd64.zip";
    const string GhVersion = "2.107.0";
    const string GhHash = "c3614688f33174151507c695fecdcf6cb66455106a6c6bcd765d6b1ef71c2135";
    const string GhUrl = "https://github.com/cli/cli/releases/download/v" + GhVersion + "/gh_" + GhVersion + "_windows_amd64.zip";
    const string ExeName = "ConsumatesCompanion.exe";
    const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run";
    const string OwnKey = @"Software\ConsumatesCompanion";
    static readonly TimeSpan UpdateEvery = TimeSpan.FromHours(6);
    static readonly UTF8Encoding Utf8 = new UTF8Encoding(false);

    public readonly ManagedAddOn[] AddOns = {
        new ManagedAddOn { Name = "Consumates", Repo = "Zmash/Consumates" },
        new ManagedAddOn { Name = "Oathbreaker", Repo = "Zmash/Oathbreaker", Private = true },
    };

    public static readonly Version Version = Assembly.GetExecutingAssembly().GetName().Version;
    public static readonly string Self = Assembly.GetExecutingAssembly().Location;

    public string Api = "https://api.github.com";
    public string Root;
    public HashSet<string> Chosen = new HashSet<string> { "Consumates", "Oathbreaker" };
    public bool UseSim = true, CloseWithWow = true;
    public bool Manual; // opened by hand: never closes by itself

    public event Action Changed = delegate { };
    public event Action<string, string> Notice = delegate { };
    public event Action Restart = delegate { };
    public event Action Finished = delegate { }; // WoW is closed and everything is done

    public DateTime? Checked;
    public volatile bool Checking;
    public bool SignedIn;
    public string SignInText; // what the sign-in is waiting for
    public int SimPercent = -1;
    public string SimProblem, Simming;
    public List<Need> Needs = new List<Need>();

    string AddOnsDir { get { return Root + @"\Interface\AddOns"; } }
    public string Data { get { return Root + @"\ConsumatesCompanion"; } }
    string SettingsFile { get { return Data + @"\settings.txt"; } }
    string SimExe { get { return Data + @"\wowsimcli-" + SimVersion + ".exe"; } }
    public string InstalledExe { get { return Data + @"\" + ExeName; } }
    public bool Configured { get { return Root != null && File.Exists(SettingsFile); } }
    public bool SimReady { get { return File.Exists(SimExe); } }
    static string Tag(Version v) { return v.ToString(3); }

    public void Log(string text) {
        try { File.AppendAllText(Data + @"\log.txt", DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss") + "  " + text + "\r\n", Utf8); } catch (IOException) { }
    }

    // ---------------------------------------------------------------- the game's folder

    // Accepts the Forever folder, the one above it, or a sibling such as _retail_
    public static string ForeverFolder(string path) {
        if (string.IsNullOrEmpty(path)) return null;
        path = path.TrimEnd('\\', '/');
        foreach (var dir in new[] { path, path + @"\_forever_", Path.GetDirectoryName(path) + @"\_forever_" })
            if (dir.EndsWith(@"\_forever_", StringComparison.OrdinalIgnoreCase) && File.Exists(dir + @"\Wow.exe")) return dir;
        return null;
    }

    static string ReadRegistry(RegistryHive hive, string key, string value) {
        using (var b = RegistryKey.OpenBaseKey(hive, RegistryView.Registry32))
        using (var k = b.OpenSubKey(key))
            return k == null ? null : k.GetValue(value) as string;
    }

    public void FindRoot() {
        var own = Path.GetDirectoryName(Self);
        Root = (Path.GetFileName(own) == "ConsumatesCompanion" ? ForeverFolder(Path.GetDirectoryName(own)) : null)
            ?? ForeverFolder(ReadRegistry(RegistryHive.CurrentUser, OwnKey, "Root"))
            ?? ForeverFolder(ReadRegistry(RegistryHive.LocalMachine, @"SOFTWARE\Blizzard Entertainment\World of Warcraft", "InstallPath"))
            ?? ForeverFolder(ReadRegistry(RegistryHive.LocalMachine, @"SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\World of Warcraft", "InstallLocation"));
    }

    // ---------------------------------------------------------------- settings

    public void Load() {
        if (!Configured) return;
        foreach (var line in File.ReadAllLines(SettingsFile)) {
            var p = line.Split(new[] { '=' }, 2);
            if (p[0] == "addons" && p.Length == 2) Chosen = new HashSet<string>(p[1].Split(',').Where(n => n != ""));
            if (p[0] == "sim" && p.Length == 2) UseSim = p[1] == "1";
            if (p[0] == "close" && p.Length == 2) CloseWithWow = p[1] == "1";
        }
        Guard(ReadResults);
    }

    // How Windows starts it: "--watch" waits for WoW, "--tray" is there right away, "" not at all
    public static string Autostart {
        get {
            var run = ReadRegistry(RegistryHive.CurrentUser, RunKey, "ConsumatesCompanion");
            return run == null ? "" : run.EndsWith(" --watch") ? "--watch" : "--tray";
        }
    }

    void SetAutostart(string how) {
        using (var run = Registry.CurrentUser.CreateSubKey(RunKey)) {
            if (how != "") run.SetValue("ConsumatesCompanion", "\"" + InstalledExe + "\" " + how);
            else run.DeleteValue("ConsumatesCompanion", false);
        }
        StartWatcher();
    }

    // The settings that have a tick in the changelog; they count at once
    public bool Setting(string key) {
        switch (key) {
            case "startWow": return Autostart == "--watch";
            case "startWindows": return Autostart == "--tray";
            case "close": return CloseWithWow;
            case "sim": return UseSim;
        }
        throw new ArgumentException(key);
    }

    public void Switch(string key, bool on) {
        if (key == "startWow") SetAutostart(on ? "--watch" : "");
        if (key == "startWindows") SetAutostart(on ? "--tray" : "");
        if (key == "close") CloseWithWow = on;
        if (key == "sim") { UseSim = on; CheckNow(); }
        Save();
    }

    void Save() {
        File.WriteAllText(SettingsFile, "addons=" + string.Join(",", Chosen) + "\r\nsim=" + (UseSim ? "1" : "0") + "\r\nclose=" + (CloseWithWow ? "1" : "0") + "\r\n", Utf8);
    }

    // The one moment the user agrees to everything
    public void Configure(string autostart) {
        Directory.CreateDirectory(Data);
        Directory.CreateDirectory(AddOnsDir);
        PutSelf();
        SetAutostart(autostart);
        using (var own = Registry.CurrentUser.CreateSubKey(OwnKey)) own.SetValue("Root", Root);
        ReadResults();
        Save();
        CheckNow();
    }

    public static bool Same(string a, string b) { return string.Equals(Path.GetFullPath(a), Path.GetFullPath(b), StringComparison.OrdinalIgnoreCase); }

    // Into its own place, unless the same or a newer one is there
    public void PutSelf() {
        if (Same(Self, InstalledExe)) return;
        if (File.Exists(InstalledExe)) {
            var there = FileVersionInfo.GetVersionInfo(InstalledExe);
            if (new Version(there.FileMajorPart, there.FileMinorPart, there.FileBuildPart, 0) >= Version) return;
        }
        Replace(InstalledExe, delegate(string to) { File.Copy(Self, to); });
    }

    // A running exe cannot be overwritten or deleted, but it can be renamed. Old ones go once nothing runs from them.
    public static void Replace(string file, Action<string> write) {
        foreach (var gone in Directory.GetFiles(Path.GetDirectoryName(file), Path.GetFileName(file) + "*.old"))
            try { File.Delete(gone); } catch (UnauthorizedAccessException) { } catch (IOException) { }
        var old = file + "." + Guid.NewGuid().ToString("N") + ".old";
        if (File.Exists(file)) File.Move(file, old);
        try { write(file); } catch {
            if (File.Exists(old)) { File.Delete(file); File.Move(old, file); }
            throw;
        }
    }

    // ---------------------------------------------------------------- waiting for WoW

    [DllImport("kernel32.dll")] static extern IntPtr OpenProcess(int access, bool inherit, int id);
    [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr handle);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool QueryFullProcessImageName(IntPtr process, int flags, StringBuilder path, ref int size);

    // Only Forever: the other versions of the game have a Wow.exe as well
    public bool GameRunning() {
        if (Root == null) return false;
        var found = false;
        foreach (var p in Process.GetProcessesByName("Wow")) using (p) {
            var handle = OpenProcess(0x1000, false, p.Id); // PROCESS_QUERY_LIMITED_INFORMATION, works for a game run as administrator too
            if (handle == IntPtr.Zero) continue;
            var path = new StringBuilder(1024);
            var size = path.Capacity;
            if (QueryFullProcessImageName(handle, 0, path, ref size) && Same(path.ToString(), Root + @"\Wow.exe")) found = true;
            CloseHandle(handle);
        }
        return found;
    }

    // A second watcher ends by itself, so this may be called any time
    public void StartWatcher() {
        if (Autostart == "--watch" && File.Exists(InstalledExe)) Process.Start(InstalledExe, "--watch");
    }

    // Windows cannot start one program with another, so this small part waits for WoW. It ends when the setting is gone
    // and makes room for a new version, because Windows does not delete an exe that still runs.
    public void Watch() {
        using (var single = new Mutex(false, "ConsumatesCompanionWatch")) {
            try { if (!single.WaitOne(0)) return; } catch (AbandonedMutexException) { }
            var version = File.GetLastWriteTimeUtc(Self);
            for (var before = false; Autostart == "--watch" && File.Exists(InstalledExe); Thread.Sleep(3000)) {
                try {
                    var now = GameRunning();
                    if (now && !before) Process.Start(InstalledExe, "--tray");
                    before = now;
                    if (File.GetLastWriteTimeUtc(InstalledExe) == version) continue;
                    single.ReleaseMutex();
                    try { Process.Start(InstalledExe, "--watch"); return; } catch { single.WaitOne(); throw; }
                } catch (System.ComponentModel.Win32Exception) { } // the exe is just being replaced
            }
        }
    }

    // ---------------------------------------------------------------- the loop

    readonly AutoResetEvent wake = new AutoResetEvent(false);
    volatile bool checkNow = true, simAgain;

    public void CheckNow() { Checking = checkNow = true; Changed(); wake.Set(); }
    public void SimAgain() { simAgain = true; wake.Set(); }

    public void Run() {
        new Thread(delegate() {
            Guard(ReadSignIn);
            Changed();
            var played = Autostart == "--watch"; // started with Windows, it waits for the first game before it may close
            while (true) {
                var game = GameRunning(); // asked before the step: WoW saves the gear when it closes, so one more step has to follow
                played |= game;
                if (Configured) Step();
                if (Configured && played && !game && MayClose && !GameRunning()) Finished();
                wake.WaitOne(TimeSpan.FromSeconds(10));
            }
        }) { IsBackground = true }.Start();
    }

    public bool MayClose { get { return CloseWithWow && !Manual && SignInText == null; } }

    // Nobody can /reload a closed game
    void Tell(string title, string text) { Notice(title, GameRunning() ? text : "It is there when you start WoW."); }

    public void Step() {
        if (checkNow || Checked == null || DateTime.Now - Checked > UpdateEvery) {
            checkNow = false;
            Checking = true;
            Changed();
            Guard(ReadSignIn);
            foreach (var a in AddOns) if (Chosen.Contains(a.Name)) Update(a);
            Guard(UpdateSelf);
            if (UseSim) Guard(GetSim);
            Checked = DateTime.Now;
            Checking = checkNow;
        }
        Guard(CheckNeeds);
        if (UseSim && SimReady) Guard(UpdateSims);
        Changed();
    }

    void Guard(Action work) {
        try { work(); } catch (Exception e) { if (Configured) Log("Error: " + e.Message); }
    }

    // ---------------------------------------------------------------- GitHub

    class Release { public Version Version; public List<Asset> Assets = new List<Asset>(); }
    class Asset { public string Name, Url, Hash; }

    string token;

    HttpWebRequest Request(string url, string accept, bool signed) {
        ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12;
        var r = (HttpWebRequest)WebRequest.Create(url);
        r.UserAgent = "ConsumatesCompanion";
        r.Accept = accept;
        r.Timeout = r.ReadWriteTimeout = 30000;
        // only ever to GitHub's API; .NET drops the header when a download redirects elsewhere
        if (signed && token != null && url.StartsWith(Api + "/", StringComparison.Ordinal)) r.Headers["Authorization"] = "Bearer " + token;
        return r;
    }

    Release Latest(ManagedAddOn a) {
        string json;
        using (var answer = Request(Api + "/repos/" + a.Repo + "/releases/latest", "application/vnd.github+json", a.Private).GetResponse())
        using (var reader = new StreamReader(answer.GetResponseStream(), Encoding.UTF8)) json = reader.ReadToEnd();
        var d = (Dictionary<string, object>)new JavaScriptSerializer { MaxJsonLength = int.MaxValue }.DeserializeObject(json);
        var tag = Regex.Match((string)d["tag_name"], @"^v?(\d+\.\d+\.\d+)$");
        if (!tag.Success) throw new InvalidDataException("unreadable version " + d["tag_name"]);
        var release = new Release { Version = new Version(tag.Groups[1].Value) };
        foreach (Dictionary<string, object> x in (object[])d["assets"]) {
            object digest;
            x.TryGetValue("digest", out digest);
            release.Assets.Add(new Asset { Name = (string)x["name"], Url = (string)x["url"], Hash = ((digest as string) ?? "").Replace("sha256:", "") });
        }
        return release;
    }

    // Downloads and checks; nothing that fails its checksum stays on disk
    string Download(string url, string hash, bool signed, Action<int> progress) {
        var file = Data + @"\" + Guid.NewGuid().ToString("N") + ".tmp"; // the sign-in downloads on its own thread
        try {
            using (var answer = Request(url, "application/octet-stream", signed).GetResponse())
            using (var from = answer.GetResponseStream())
            using (var to = File.Create(file)) {
                var buffer = new byte[81920];
                long done = 0, last = -1;
                for (int n; (n = from.Read(buffer, 0, buffer.Length)) > 0; ) {
                    to.Write(buffer, 0, n);
                    done += n;
                    var percent = answer.ContentLength > 0 ? done * 100 / answer.ContentLength : 0;
                    if (percent != last) { last = percent; progress((int)percent); Changed(); }
                }
            }
            using (var sha = SHA256.Create())
            using (var f = File.OpenRead(file))
                if (!BitConverter.ToString(sha.ComputeHash(f)).Replace("-", "").Equals(hash, StringComparison.OrdinalIgnoreCase))
                    throw new InvalidDataException("the download does not match its checksum, not using it");
            return file;
        } catch { File.Delete(file); throw; } finally { progress(-1); }
    }

    // ---------------------------------------------------------------- add-ons

    string TocField(string folder, string field) {
        var toc = AddOnsDir + @"\" + folder + @"\" + folder + ".toc";
        if (!File.Exists(toc)) return null;
        var m = Regex.Match(File.ReadAllText(toc), "^## " + field + @":[ \t]*(.+?)\s*$", RegexOptions.Multiline);
        return m.Success ? m.Groups[1].Value : null;
    }

    public string Installed(string addon) { return Root == null ? null : TocField(addon, "Version"); }

    void Update(ManagedAddOn a) {
        a.Problem = null;
        a.NeedsLogin = false;
        try {
            if (a.Private && token == null) { a.NeedsLogin = true; a.Problem = "Needs a GitHub sign-in"; return; }
            var release = Latest(a);
            Version have;
            if (Version.TryParse(Installed(a.Name) ?? "", out have) && release.Version <= have) return; // never back to an older one
            var name = a.Name + "-" + Tag(release.Version) + ".zip";
            var asset = release.Assets.FirstOrDefault(x => x.Name == name);
            if (asset == null) throw new InvalidDataException("the release has no " + name);
            a.Percent = 0;
            Changed();
            Install(Download(asset.Url, asset.Hash, a.Private, p => a.Percent = p), a.Name);
            Log(a.Name + " updated to " + Tag(release.Version));
            Tell(a.Name + " " + Tag(release.Version) + " installed", "Type /reload in game to load it.");
        } catch (WebException e) {
            var answer = e.Response as HttpWebResponse;
            var code = answer == null ? 0 : (int)answer.StatusCode;
            a.NeedsLogin = a.Private && (code == 401 || code == 404);
            a.Problem = a.NeedsLogin ? "This GitHub account has no access" : code == 404 ? "No release on GitHub yet" : "GitHub did not answer, trying again later";
            Log(a.Name + ": " + a.Problem + " (" + e.Message + ")");
        } catch (Exception e) {
            a.Problem = "Update failed: " + e.Message;
            Log(a.Name + ": " + a.Problem);
        } finally { a.Percent = -1; }
    }

    // Unpacks a release over an installed add-on and keeps the old version as a backup
    void Install(string zip, string addon) {
        var fresh = Data + @"\new";
        if (Directory.Exists(fresh)) Directory.Delete(fresh, true);
        try {
            using (var archive = ZipFile.OpenRead(zip)) {
                var names = archive.Entries.Select(e => e.FullName.Replace('\\', '/')).ToList();
                var allowed = new Regex("^" + Regex.Escape(addon) + "(_[A-Za-z0-9]+)?/");
                if (!names.Contains(addon + "/" + addon + ".toc") || names.Any(n => !allowed.IsMatch(n) || n.Contains(":") || n.Split('/').Contains("..")))
                    throw new InvalidDataException("unexpected files in the ZIP, skipped");
                archive.ExtractToDirectory(fresh);
            }
        } finally { File.Delete(zip); }
        foreach (var folder in Directory.GetDirectories(fresh)) {
            var name = Path.GetFileName(folder);
            var target = AddOnsDir + @"\" + name;
            var backup = Data + @"\backup\" + name;
            if (Directory.Exists(backup)) Directory.Delete(backup, true);
            if (Directory.Exists(target)) CopyAll(target, backup);
            try { CopyAll(folder, target); } catch {
                if (Directory.Exists(backup)) CopyAll(backup, target);
                throw;
            }
            foreach (var file in Directory.GetFiles(target, "*", SearchOption.AllDirectories)) // what the new version no longer has
                if (!File.Exists(folder + file.Substring(target.Length))) File.Delete(file);
        }
        Directory.Delete(fresh, true);
    }

    static void CopyAll(string from, string to) {
        Directory.CreateDirectory(to);
        foreach (var dir in Directory.GetDirectories(from, "*", SearchOption.AllDirectories)) Directory.CreateDirectory(to + dir.Substring(from.Length));
        foreach (var file in Directory.GetFiles(from, "*", SearchOption.AllDirectories)) File.Copy(file, to + file.Substring(from.Length), true);
    }

    // The companion is part of the Consumates release
    void UpdateSelf() {
        if (!Same(Self, InstalledExe)) return;
        Release release;
        try { release = Latest(AddOns[0]); } catch (WebException) { return; } // Update(Consumates) has told already
        var asset = release.Assets.FirstOrDefault(x => x.Name == ExeName);
        if (asset == null || release.Version <= new Version(Tag(Version))) return;
        var file = Download(asset.Url, asset.Hash, false, p => { });
        var inside = FileVersionInfo.GetVersionInfo(file);
        if (inside.FileMajorPart != release.Version.Major || inside.FileMinorPart != release.Version.Minor || inside.FileBuildPart != release.Version.Build) {
            File.Delete(file);
            throw new InvalidDataException("the companion in the release has another version, skipped"); // else it would restart forever
        }
        Replace(InstalledExe, delegate(string to) { File.Move(file, to); });
        Log("Companion updated to " + Tag(release.Version));
        Restart();
    }

    // ---------------------------------------------------------------- other add-ons that have to be there

    static readonly Dictionary<string, string[]> Known = new Dictionary<string, string[]> {
        { "EllesmereUI", new[] { "EllesmereUI", "https://www.curseforge.com/projects/1477613" } },
        { "Auctionator", new[] { "Auctionator", "https://www.curseforge.com/wow/addons/auctionator" } },
        { "ZygorGuidesViewerForever", new[] { "Zygor Guides Viewer", null } },
    };

    void CheckNeeds() {
        var needs = new List<Need>();
        foreach (var a in AddOns.Where(x => Chosen.Contains(x.Name))) {
            foreach (var part in (TocField(a.Name, "Dependencies") ?? "").Split(',')) {
                var folder = part.Trim();
                if (folder == "" || AddOns.Any(m => m.Name == folder)) continue;
                var need = needs.FirstOrDefault(n => n.Folder == folder);
                if (need != null) need.Why += " and " + a.Name; else needs.Add(new Need { Folder = folder, Why = "Required by " + a.Name });
            }
            if (a.Name == "Consumates") needs.Add(new Need { Folder = "Auctionator", Why = "For prices and auction house search" });
        }
        foreach (var n in needs) {
            string[] known;
            n.Title = Known.TryGetValue(n.Folder, out known) ? known[0] : n.Folder;
            n.Url = known == null ? null : known[1];
            var dir = AddOnsDir + @"\" + n.Folder;
            n.Installed = Directory.Exists(dir) && Directory.GetFiles(dir, n.Folder + "*.toc").Length > 0; // some ship Name_Flavor.toc
        }
        var news = needs.Where(n => !n.Installed && !Needs.Any(o => o.Folder == n.Folder && !o.Installed)).Select(n => n.Title).ToArray();
        Needs = needs;
        if (news.Length == 0) return;
        Log("Missing: " + string.Join(", ", news));
        Notice(string.Join(", ", news) + (news.Length == 1 ? " is missing" : " are missing"), "Open the companion to see what needs it.");
    }

    public bool Attention {
        get { return Configured && (Needs.Any(n => !n.Installed) || AddOns.Any(a => Chosen.Contains(a.Name) && a.Problem != null && Installed(a.Name) == null)); }
    }

    // ---------------------------------------------------------------- signing in, with GitHub's own tool

    string Gh() {
        var own = Root == null ? null : Data + @"\gh.exe";
        if (own != null && File.Exists(own)) return own;
        return (Environment.GetEnvironmentVariable("PATH") ?? "").Split(';').Select(p => p.Trim()).Where(p => p != "" && p.IndexOfAny(Path.GetInvalidPathChars()) < 0)
            .Select(p => Path.Combine(p, "gh.exe")).FirstOrDefault(File.Exists);
    }

    public bool HasGh { get { return Gh() != null; } }

    static ProcessStartInfo Quiet(string exe, string arguments) {
        return new ProcessStartInfo(exe, arguments) { UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true, RedirectStandardError = true };
    }

    void ReadSignIn() {
        string found = null;
        var gh = Gh();
        if (gh != null)
            using (var p = Process.Start(Quiet(gh, "auth token --hostname github.com"))) {
                p.ErrorDataReceived += delegate { };
                p.BeginErrorReadLine();
                var answer = p.StandardOutput.ReadToEnd().Trim();
                p.WaitForExit();
                if (p.ExitCode == 0 && answer != "") found = answer;
            }
        token = found;
        SignedIn = token != null;
    }

    public void SignIn() {
        if (SignInText != null) return;
        SignInText = "Starting";
        Changed();
        new Thread(delegate() {
            string problem = null;
            try {
                if (Gh() == null) {
                    Directory.CreateDirectory(Data);
                    var zip = Download(GhUrl, GhHash, false, p => SignInText = "Downloading GitHub's sign-in tool" + (p < 0 ? "" : ", " + p + "%"));
                    using (var archive = ZipFile.OpenRead(zip)) archive.Entries.First(e => e.Name == "gh.exe").ExtractToFile(Data + @"\gh.exe", true);
                    File.Delete(zip);
                }
                var start = Quiet(Gh(), "auth login --hostname github.com --git-protocol https --web --skip-ssh-key");
                start.EnvironmentVariables["GH_PROMPT_DISABLED"] = "1";
                start.RedirectStandardInput = true;
                using (var p = Process.Start(start)) {
                    p.StandardInput.Close();
                    p.OutputDataReceived += delegate { };
                    p.BeginOutputReadLine();
                    for (string line; (line = p.StandardError.ReadLine()) != null; ) {
                        var code = Regex.Match(line, "[0-9A-Z]{4}-[0-9A-Z]{4}");
                        if (!code.Success) continue;
                        SignInText = "Enter " + code.Value + " on github.com/login/device";
                        Changed();
                        Process.Start("https://github.com/login/device");
                    }
                    p.WaitForExit();
                }
                ReadSignIn();
                if (!SignedIn) problem = "The sign-in did not finish";
            } catch (Exception e) { problem = "Sign-in failed: " + e.Message; }
            SignInText = null;
            foreach (var a in AddOns.Where(x => x.Private)) { a.Problem = problem; a.NeedsLogin = problem != null; }
            Changed();
            if (SignedIn) CheckNow();
        }) { IsBackground = true }.Start();
    }

    // ---------------------------------------------------------------- the sim

    void GetSim() {
        if (SimReady) return;
        SimProblem = null;
        try {
            var zip = Download(SimUrl, SimHash, false, p => SimPercent = p);
            using (var archive = ZipFile.OpenRead(zip))
                archive.Entries.First(e => e.Name.StartsWith("wowsimcli") && e.Name.EndsWith(".exe")).ExtractToFile(SimExe, true);
            File.Delete(zip);
            Log("WoWSims " + SimVersion + " installed");
        } catch (Exception e) { SimProblem = "Download failed: " + e.Message; throw; }
    }

    // Item id -> where WoWSims wants it. Items missing here are simply not scored.
    static readonly Dictionary<int, string[]> Items = new Dictionary<int, string[]> {
        { 13452, new[] { "elixir", "elixir_of_the_mongoose" } }, { 9206, new[] { "elixir", "elixir_of_greater_strength" } },
        { 13454, new[] { "elixir", "greater_arcane_elixir" } }, { 9155, new[] { "elixir", "arcane_elixir" } },
        { 250341, new[] { "elixir", "greater_mageblood_elixir" } }, { 12217, new[] { "extra", "dragonbreath_chili" } },
        { 250067, new[] { "food", "bat_hachee" } }, { 13934, new[] { "food", "mightfish_steak" } },
        { 3824, new[] { "mh_imbue", "shadow_oil" } }, { 12643, new[] { "mh_imbue", "dense_weightstone" } },
        { 12404, new[] { "oh_imbue", "dense_sharpening_stone" } }, { 8928, new[] { "mh_weapon_imbue", "instant_poison_vi" } },
        { 8985, new[] { "oh_weapon_imbue", "deadly_poison_iv" } }, { 13444, new[] { "resource_pot potions", "major_mana_potion" } },
        { 20520, new[] { "conjured conjured_items", "dark_rune" } }, { 13512, new[] { "flask", "flask_of_supreme_power" } },
        { 274273, new[] { "flask", "flask_of_natural_accuracy" } }, { 274274, new[] { "flask", "flask_of_natural_aggression" } },
        { 274275, new[] { "flask", "flask_of_natural_precision" } }, { 274276, new[] { "flask", "flask_of_natural_swiftness" } },
    };
    static readonly int[] Flasks = { 13512, 274273, 274274, 274275, 274276 };

    static string Number(double n) { return n.ToString("0.0", CultureInfo.InvariantCulture); }

    double Sim(string template, IEnumerable<int> ids, string bonus = "") {
        var slots = new SortedDictionary<string, string>(StringComparer.Ordinal);
        foreach (var id in ids.Where(Items.ContainsKey))
            foreach (var slot in Items[id][0].Split(' ')) slots[slot] = slots.ContainsKey(slot) ? slots[slot] + ", " + Items[id][1] : Items[id][1];
        File.WriteAllText(Data + @"\run.siml", template.Replace("{{bonus}}", bonus).Replace("{{consumables}}", string.Join("\n", slots.Select(s => "  " + s.Key + " " + s.Value))), Utf8);
        using (var p = Process.Start(Quiet(SimExe, "sim --infile \"" + Data + "\\run.siml\""))) {
            var errors = new StringBuilder();
            p.ErrorDataReceived += delegate(object s, DataReceivedEventArgs e) { errors.Append(e.Data); };
            p.BeginErrorReadLine();
            using (new Timer(delegate { try { p.Kill(); } catch (InvalidOperationException) { } }, null, 120000, Timeout.Infinite)) {
                var answer = p.StandardOutput.ReadToEnd();
                p.WaitForExit();
                var m = Regex.Match(answer, "^\\{\"raidMetrics\":\\{\"dps\":\\{\"avg\":([\\d.]+)");
                if (!m.Success) throw new InvalidDataException("WoWSims: " + answer.Substring(0, Math.Min(300, answer.Length)) + errors);
                return double.Parse(m.Groups[1].Value, CultureInfo.InvariantCulture);
            }
        }
    }

    static string Template(string spec) {
        using (var s = Assembly.GetExecutingAssembly().GetManifestResourceStream(spec + ".siml"))
            return s == null ? null : new StreamReader(s, Encoding.UTF8).ReadToEnd();
    }

    // Export: SIM1;name;spec;race;level;talents;slot=item:enchant:suffix,...;item:normal:cheap,...
    static string Filled(string[] x) {
        var template = Template(x[2]);
        if (template == null) return null; // healers: nothing to score
        var race = x[3] == "Scourge" ? "undead" : x[3] == "NightElf" ? "night_elf" : x[3].ToLowerInvariant();
        var gear = x[6].Split(',').Select(g => {
            var p = g.Split('=', ':');
            return "  " + p[0] + " `{\"id\":" + p[1] + (p[2] == "0" ? "" : ",\"enchant\":" + p[2]) + (p[3] == "0" ? "" : ",\"randomSuffix\":" + p[3]) + "}`";
        });
        return template.Replace("{{gear}}", string.Join("\n", gear) + "{{bonus}}").Replace("{{race}}", race).Replace("{{talents}}", x[5]);
    }

    string SimCharacter(string export) {
        var x = export.Split(';');
        var template = Filled(x);
        if (template == null) return null;
        var list = x[7].Split(',').Select(e => e.Split(':').Select(int.Parse).ToArray()).ToList();
        var normal = list.Where(e => e[1] > 0).Select(e => e[0]).ToList();
        var cheap = list.Where(e => e[2] > 0).Select(e => e[0]).ToList();

        Simming = x[1];
        Changed();
        Log("Simming " + x[1] + " (" + x[2] + ")");
        var dps = new SortedDictionary<int, double>();
        double bare = Sim(template, new int[0]), full = Sim(template, normal), less = Sim(template, cheap), best = 0;
        // an item is worth what the full list loses without it
        foreach (var id in normal.Where(Items.ContainsKey)) dps[id] = full - Sim(template, normal.Where(i => i != id));
        foreach (var id in cheap.Where(i => Items.ContainsKey(i) && !normal.Contains(i))) dps[id] = less - Sim(template, cheap.Where(i => i != id));
        foreach (var id in Flasks) {
            dps[id] = Sim(template, normal.Concat(new[] { id })) - full;
            best = Math.Max(best, dps[id]);
        }
        Log("Done: " + x[1] + ", " + Number(bare) + " DPS without, " + Number(full + best) + " with everything");
        return "\t[\"" + x[1] + "|" + x[2] + "\"] = { export = \"" + export + "\", version = \"" + SimVersion + "\", at = " + DateTimeOffset.UtcNow.ToUnixTimeSeconds()
            + ", base = " + Number(bare) + ", Normal = " + Number(full + best) + ", Cheap = " + Number(less)
            + ", dps = { " + string.Join(", ", dps.Select(d => "[" + d.Key + "] = " + Number(d.Value))) + " } },";
    }

    // What one point of a stat is worth in DPS, for StormScore. Names as Pawn reads them from items: hit, crit, haste and expertise
    // count per 1% (10, 14, 10 and 10 rating at level 60).
    static readonly object[][] Stats = {
        new object[] { "Strength", "stats(strength=40)", 40 }, new object[] { "Agility", "stats(agility=40)", 40 },
        new object[] { "Intellect", "stats(intellect=40)", 40 }, new object[] { "Spirit", "stats(spirit=40)", 40 },
        new object[] { "Ap", "stats(attack_power=80)", 80 }, new object[] { "SpellDamage", "stats(spell_damage=40)", 40 },
        new object[] { "NatureSpellDamage", "stats(nature_damage=40)", 40 }, new object[] { "FireSpellDamage", "stats(fire_damage=40)", 40 },
        new object[] { "Mp5", "stats(mp5=20)", 20 }, new object[] { "HitRating", "stats(hit_rating=20)", 2 },
        new object[] { "CritRating", "stats(crit_rating=28)", 2 }, new object[] { "HasteRating", "stats(haste_rating=20)", 2 },
        new object[] { "ExpertiseRating", "stats(expertise_rating=20)", 2 }, new object[] { "ArmorPenetration", "stats(armor_penetration=100)", 100 },
        new object[] { "SpellPenetration", "stats(spell_piercing=20)", 20 }, new object[] { "MeleeDps", "pseudo_stats(main_hand_dps=5)", 5 },
    };

    bool WantsWeights(string spec) { return spec == "ENHANCEMENT" && File.Exists(AddOnsDir + @"\StormScore\StormScore.toc"); }

    string AddWeights(string export, string line) {
        var x = export.Split(';');
        var template = Filled(x);
        var flask = Flasks.OrderByDescending(id => double.Parse(Regex.Match(line, "\\[" + id + "\\] = (-?[\\d.]+)").Groups[1].Value, CultureInfo.InvariantCulture)).First();
        var ids = x[7].Split(',').Select(e => e.Split(':').Select(int.Parse).ToArray()).Where(e => e[1] > 0).Select(e => e[0]).Concat(new[] { flask }).ToList();
        Simming = x[1];
        Changed();
        Log("Stat weights for " + x[1]);
        var full = Sim(template, ids);
        var weights = Stats.Select(s => s[0] + " = " + ((Sim(template, ids, "\n  bonus_stats(" + s[1] + ")") - full) / (int)s[2]).ToString("0.0000", CultureInfo.InvariantCulture)).ToArray();
        return line.Substring(0, line.Length - " },".Length) + ", weights = { dps = " + Number(full) + ", " + string.Join(", ", weights) + " } },";
    }

    static readonly Regex Export = new Regex("\\[\"sim\"\\] = \"(SIM1;[^;\"\\\\|]+;[A-Z]+;[A-Za-z]+;\\d+;[\\d-]*;[a-z0-9_]+=\\d+:\\d+:\\d+(?:,[a-z0-9_]+=\\d+:\\d+:\\d+)*;\\d+:\\d+:\\d+(?:,\\d+:\\d+:\\d+)*)\"");
    readonly SortedDictionary<string, string> results = new SortedDictionary<string, string>(StringComparer.Ordinal); // "name|spec" -> line of Data.lua
    readonly HashSet<string> skipped = new HashSet<string>();

    public List<SimResult> Results() {
        var list = new List<SimResult>();
        string[] lines;
        lock (results) lines = results.Values.ToArray();
        foreach (var line in lines) {
            var m = Regex.Match(line, "^\\t\\[\"([^|\"]+)\\|([A-Z]+)\"\\].*?export = \"(?:[^;]*;){4}(\\d+);.*?Normal = ([\\d.]+)");
            if (!m.Success) continue;
            var at = Regex.Match(line, @"\bat = (\d+)");
            list.Add(new SimResult { Name = m.Groups[1].Value, Spec = m.Groups[2].Value, Level = int.Parse(m.Groups[3].Value),
                Dps = Math.Round(double.Parse(m.Groups[4].Value, CultureInfo.InvariantCulture)) + " DPS",
                At = at.Success ? DateTimeOffset.FromUnixTimeSeconds(long.Parse(at.Groups[1].Value)).LocalDateTime : (DateTime?)null });
        }
        return list;
    }

    void ReadResults() {
        var file = AddOnsDir + @"\Consumates_Sim\Data.lua";
        lock (results) {
            results.Clear();
            if (File.Exists(file))
                foreach (var line in File.ReadAllLines(file, Utf8)) {
                    var m = Regex.Match(line, "^\\t\\[\"([^\"]+)\"\\]");
                    if (m.Success) results[m.Groups[1].Value] = line;
                }
        }
        WriteResults();
    }

    // Twice: Consumates_Sim loads with the game, Consumates_SimLive when the add-on asks for it, so fresh values may come without a /reload
    void WriteResults() {
        string[] lines;
        lock (results) lines = results.Values.ToArray();
        foreach (var name in new[] { "Consumates_Sim", "Consumates_SimLive" }) {
            var dir = AddOnsDir + @"\" + name;
            Directory.CreateDirectory(dir);
            File.WriteAllText(dir + @"\" + name + ".toc", "## Interface: 16001\n## Title: Consumates Sim values\n## Notes: Written by the Consumates Companion.\n## Version: "
                + SimVersion + "\n" + (name == "Consumates_SimLive" ? "## LoadOnDemand: 1\n" : "") + "\nData.lua\n", Utf8);
            File.WriteAllText(dir + @"\Data.lua", "ConsumatesSim = {\n" + string.Join("\n", lines) + "\n}\n", Utf8);
        }
    }

    void UpdateSims() {
        var all = simAgain;
        simAgain = false;
        if (all) skipped.Clear();
        var accounts = Root + @"\WTF\Account";
        if (!Directory.Exists(accounts)) return;
        foreach (var account in Directory.GetDirectories(accounts)) {
            var file = account + @"\SavedVariables\Consumates.lua";
            if (!File.Exists(file)) continue;
            foreach (Match m in Export.Matches(File.ReadAllText(file, Utf8))) {
                var export = m.Groups[1].Value;
                var x = export.Split(';');
                var key = x[1] + "|" + x[2];
                string known;
                lock (results) results.TryGetValue(key, out known);
                if (skipped.Contains(export)) continue;
                var line = !all && known != null && known.Contains("export = \"" + export + "\", version = \"" + SimVersion + "\"") ? known : null;
                if (line != null && (line.Contains("weights = ") || !WantsWeights(x[2]))) continue;
                try {
                    if (line == null) {
                        line = SimCharacter(export);
                        if (line == null) { skipped.Add(export); continue; }
                        lock (results) results[key] = line;
                        WriteResults();
                        Tell("Sim ready for " + x[1], "Type /reload in game to use the new values.");
                    }
                    if (!WantsWeights(x[2])) continue;
                    line = AddWeights(export, line); // after the notice: the consumables do not have to wait for it
                    lock (results) results[key] = line;
                    WriteResults();
                } catch (Exception e) {
                    skipped.Add(export); // tried again when the gear changes or the companion restarts
                    Log("Sim failed for " + key + ": " + e.Message);
                } finally { Simming = null; }
            }
        }
    }
}
