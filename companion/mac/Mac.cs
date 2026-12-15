// What the engine needs from macOS. Windows.cs is the same for Windows.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Security;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;
using System.Threading;

partial class Engine {
    const string Exe = "", AppName = "Consumates Companion.app", Agent = "com.zmash.consumates.companion";
    static readonly bool Arm = RuntimeInformation.OSArchitecture == Architecture.Arm64;
    static readonly string AssetName = Arm ? "ConsumatesCompanion-mac-apple-silicon.zip" : "ConsumatesCompanion-mac-intel.zip";
    static readonly string SimZip = Arm ? "wowsimcli_darwin_arm64.zip" : "wowsimcli_darwin_amd64.zip";
    static readonly string SimHash = Arm ? "9de7a06e0eeee94e4473b4af5a2a794f711c5798f96d4a6dff48c19af0972795" : "f4881995c465124d001e2614911d13156d06237500d0c3b01b93ae6f13243079";
    static readonly string GhZip = Arm ? "macOS_arm64.zip" : "macOS_amd64.zip";
    static readonly string GhHash = Arm ? "91e143fc21df77ec3130b7e68711f71075dd6aae330296f25fc8819a2f574fbe" : "fdaeb8bc75e2af94ef5beb57723c9d7521e546070479dffa370f98de95f006be";

    // The app, not the program inside it
    public static readonly string Self = Regex.Replace(AppContext.BaseDirectory.TrimEnd('/'), @"(\.app)/Contents/MacOS$", "$1");
    static string Inside(string app) { return app + "/Contents/MacOS/ConsumatesCompanion"; }

    static readonly string Home = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
    public static string Support { get { return Directory.CreateDirectory(Home + "/Library/Application Support/ConsumatesCompanion").FullName; } }

    // An app started from the Finder does not get the shell's PATH
    static string SearchPath { get { return Environment.GetEnvironmentVariable("PATH") + ":/opt/homebrew/bin:/usr/local/bin"; } }

    static object ReadJson(string json) { using (var d = JsonDocument.Parse(json)) return Plain(d.RootElement); }
    static object Plain(JsonElement e) {
        switch (e.ValueKind) {
            case JsonValueKind.Object: return e.EnumerateObject().ToDictionary(p => p.Name, p => Plain(p.Value));
            case JsonValueKind.Array: return e.EnumerateArray().Select(Plain).ToArray();
            case JsonValueKind.String: return e.GetString();
            case JsonValueKind.Null: return null;
            default: return e.GetRawText();
        }
    }

    static void Tool(string program, params string[] arguments) {
        using (var p = Process.Start(new ProcessStartInfo(program, arguments))) {
            p.WaitForExit();
            if (p.ExitCode != 0) throw new IOException(Path.GetFileName(program) + " failed with " + p.ExitCode);
        }
    }

    static void MakeRunnable(string file) { File.SetUnixFileMode(file, File.GetUnixFileMode(file) | UnixFileMode.UserExecute); }
    public static void OpenUrl(string url) { Tool("/usr/bin/open", url); }

    public static void Notify(string title, string text) {
        Tool("/usr/bin/osascript", "-e", "on run a", "-e", "display notification (item 2 of a) with title (item 1 of a)", "-e", "end run", title, text);
    }

    // ---------------------------------------------------------------- the game's folder

    static bool HasGame(string dir) { return Directory.Exists(dir) && Directory.GetDirectories(dir, "World of Warcraft*.app").Length > 0; }

    static IEnumerable<string> Places() {
        var known = Support + "/root.txt";
        if (File.Exists(known)) yield return File.ReadAllText(known).Trim();
        foreach (var applications in new[] { "/Applications", Home + "/Applications", Home + "/Games" }) yield return applications + "/World of Warcraft";
        foreach (var volume in Directory.GetDirectories("/Volumes"))
            foreach (var between in new[] { "", "/Applications", "/Games" }) yield return volume + between + "/World of Warcraft";
    }

    void RememberRoot() { File.WriteAllText(Support + "/root.txt", Root); }

    // ---------------------------------------------------------------- starting

    static string AgentFile { get { return Home + "/Library/LaunchAgents/" + Agent + ".plist"; } }

    // How macOS starts it at login: "--watch" waits for WoW, "--tray" is there right away, "" not at all
    public static string Autostart {
        get {
            if (!File.Exists(AgentFile)) return "";
            return File.ReadAllText(AgentFile).Contains("<string>--watch</string>") ? "--watch" : "--tray";
        }
    }

    void SetAutostart(string how) {
        if (how == "") File.Delete(AgentFile);
        else {
            Directory.CreateDirectory(Path.GetDirectoryName(AgentFile));
            // AbandonProcessGroup: what this starts may outlive it
            File.WriteAllText(AgentFile, "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n"
                + "<plist version=\"1.0\"><dict>\n<key>Label</key><string>" + Agent + "</string>\n<key>ProgramArguments</key><array><string>"
                + SecurityElement.Escape(Inside(InstalledExe)) + "</string><string>" + how + "</string></array>\n"
                + "<key>RunAtLoad</key><true/>\n<key>AbandonProcessGroup</key><true/>\n</dict></plist>\n", Utf8);
        }
        StartWatcher();
    }

    // -n: a second one, which then finds the first by its lock; -g: never in front of the game
    public static void Launch(string app, string arguments) { Tool("/usr/bin/open", new[] { "-n", arguments.Contains("--tray") ? "-g" : "-F", app, "--args" }.Concat(arguments.Split(' ')).ToArray()); }
    static void LaunchWatcher(string app) { Process.Start(new ProcessStartInfo(Inside(app), "--watch")).Dispose(); }

    // ---------------------------------------------------------------- the program file

    static DateTime Stamp(string app) { return File.GetLastWriteTimeUtc(app + "/Contents/Info.plist"); }

    // Without the download mark: macOS would run a marked copy from a random place, where it cannot find the game
    static void CopyApp(string from, string to) { Tool("/usr/bin/ditto", "--noqtn", from, to); }

    string Unpack(string download) {
        var dir = Data + "/new-app";
        if (Directory.Exists(dir)) Directory.Delete(dir, true);
        try { Tool("/usr/bin/ditto", "-x", "-k", download, dir); } finally { File.Delete(download); }
        return dir + "/" + AppName;
    }

    static Version VersionOf(string app) {
        var plist = app + "/Contents/Info.plist";
        var m = File.Exists(plist) ? Regex.Match(File.ReadAllText(plist), @"<key>CFBundleShortVersionString</key>\s*<string>(\d+\.\d+\.\d+)</string>") : Match.Empty;
        return new Version(m.Success ? m.Groups[1].Value + ".0" : "0.0.0.0");
    }

    // ---------------------------------------------------------------- one at a time

    // null: another one has it
    public static IDisposable TryLock(string name, int wait) {
        for (var waited = 0; ; waited += 200) {
            try { return new FileStream(Support + "/" + name + ".lock", FileMode.OpenOrCreate, FileAccess.ReadWrite, FileShare.None); } catch (IOException) { }
            if (waited >= wait) return null;
            Thread.Sleep(200);
        }
    }

    // ---------------------------------------------------------------- the game

    [DllImport("/usr/lib/libproc.dylib")] static extern int proc_listallpids(int[] ids, int bytes);
    [DllImport("/usr/lib/libproc.dylib")] static extern int proc_pidpath(int id, byte[] path, uint size);

    // Only Forever: every version of the game has its app in its own folder
    public bool GameRunning() {
        if (Root == null) return false;
        var ids = new int[16384];
        var count = Math.Min(proc_listallpids(ids, ids.Length * sizeof(int)), ids.Length);
        var path = new byte[4096];
        var game = new Regex("^" + Regex.Escape(Root) + @"/World of Warcraft[^/]*\.app/Contents/MacOS/", RegexOptions.IgnoreCase);
        for (var i = 0; i < count; i++) {
            var size = proc_pidpath(ids[i], path, (uint)path.Length);
            if (size > 0 && game.IsMatch(Encoding.UTF8.GetString(path, 0, size))) return true;
        }
        return false;
    }
}
