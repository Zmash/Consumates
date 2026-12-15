// What the engine needs from Windows. mac/Mac.cs is the same for macOS.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Web.Script.Serialization;
using Microsoft.Win32;

partial class Engine {
    const string Exe = ".exe", AppName = "ConsumatesCompanion.exe", AssetName = AppName;
    const string SimZip = "wowsimcli_windows_amd64.zip", SimHash = "24f615553290b3fc6bc6f78f8846067cbc7cc14cc903ebafaedb8d24bb1d144e";
    const string GhZip = "windows_amd64.zip", GhHash = "c3614688f33174151507c695fecdcf6cb66455106a6c6bcd765d6b1ef71c2135";
    const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run";
    const string OwnKey = @"Software\ConsumatesCompanion";

    public static readonly string Self = Assembly.GetExecutingAssembly().Location;
    static string SearchPath { get { return Environment.GetEnvironmentVariable("PATH") ?? ""; } }

    static object ReadJson(string json) { return new JavaScriptSerializer { MaxJsonLength = int.MaxValue }.DeserializeObject(json); }
    static void MakeRunnable(string file) { }
    static void OpenUrl(string url) { Process.Start(url); }

    // ---------------------------------------------------------------- the game's folder

    static string ReadRegistry(RegistryHive hive, string key, string value) {
        using (var b = RegistryKey.OpenBaseKey(hive, RegistryView.Registry32))
        using (var k = b.OpenSubKey(key))
            return k == null ? null : k.GetValue(value) as string;
    }

    static bool HasGame(string dir) { return File.Exists(Path.Combine(dir, "Wow.exe")); }

    static IEnumerable<string> Places() {
        yield return ReadRegistry(RegistryHive.CurrentUser, OwnKey, "Root");
        yield return ReadRegistry(RegistryHive.LocalMachine, @"SOFTWARE\Blizzard Entertainment\World of Warcraft", "InstallPath");
        yield return ReadRegistry(RegistryHive.LocalMachine, @"SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\World of Warcraft", "InstallLocation");
    }

    void RememberRoot() { using (var own = Registry.CurrentUser.CreateSubKey(OwnKey)) own.SetValue("Root", Root); }

    // ---------------------------------------------------------------- starting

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

    public static void Launch(string app, string arguments) { Process.Start(app, arguments); }
    static void LaunchWatcher(string app) { Process.Start(app, "--watch"); }

    // ---------------------------------------------------------------- the program file

    static DateTime Stamp(string app) { return File.GetLastWriteTimeUtc(app); }
    static void CopyApp(string from, string to) { File.Copy(from, to); }
    static string Unpack(string download) { return download; }

    static Version VersionOf(string app) {
        var v = FileVersionInfo.GetVersionInfo(app);
        return new Version(v.FileMajorPart, v.FileMinorPart, v.FileBuildPart, 0);
    }

    // ---------------------------------------------------------------- one at a time

    class Held : IDisposable {
        public Mutex Mutex;
        public void Dispose() { Mutex.ReleaseMutex(); Mutex.Dispose(); }
    }

    // null: another one has it
    public static IDisposable TryLock(string name, int wait) {
        var mutex = new Mutex(false, name);
        try { if (!mutex.WaitOne(wait)) { mutex.Dispose(); return null; } } catch (AbandonedMutexException) { }
        return new Held { Mutex = mutex };
    }

    // ---------------------------------------------------------------- the game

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
            if (QueryFullProcessImageName(handle, 0, path, ref size) && Same(path.ToString(), Path.Combine(Root, "Wow.exe"))) found = true;
            CloseHandle(handle);
        }
        return found;
    }
}
