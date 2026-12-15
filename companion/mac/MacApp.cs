// The companion's face on macOS: one small window and the icon in the menu bar. The same pages as App.cs on Windows.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Runtime.CompilerServices;
using Avalonia;
using Avalonia.Automation;
using Avalonia.Controls;
using Avalonia.Controls.ApplicationLifetimes;
using Avalonia.Input;
using Avalonia.Interactivity;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Platform.Storage;
using Avalonia.Styling;
using Avalonia.Themes.Fluent;
using Avalonia.Threading;

static class Program {
    [STAThread]
    static int Main(string[] args) {
        Func<string, string> option = name => { var i = Array.IndexOf(args, name); return i >= 0 && i + 1 < args.Length ? args[i + 1] : null; };
        var engine = new Engine();
        if (option("--api") != null) engine.Api = option("--api");
        if (option("--root") != null) engine.Root = Path.GetFullPath(option("--root")); else engine.FindRoot();

        if (args.Contains("--once")) { // one round without a window, for the tests
            engine.Load();
            if (!engine.Configured) return 1;
            engine.Step();
            return 0;
        }
        if (args.Contains("--watch")) { engine.Watch(); return 0; }
        try { return Show(engine, args); } catch (Exception e) { // never just vanish
            if (engine.Configured) engine.Log("Crashed: " + e);
            try { Engine.Notify("Consumates Companion", "Something went wrong: " + e.Message); } catch (Exception) { }
            return 1;
        }
    }

    // On its own, so that the watcher never loads the window's libraries
    [MethodImpl(MethodImplOptions.NoInlining)]
    static int Show(Engine engine, string[] args) {
        var tray = args.Contains("--tray"); // nobody opened it by hand
        engine.Manual = !tray || args.Contains("--stay");
        var wish = Engine.Support + "/open"; // a second start only opens the window of the first
        var single = Engine.TryLock("ConsumatesCompanion", args.Contains("--restarted") ? 15000 : tray ? 5000 : 0);
        if (single == null) { if (!tray) File.WriteAllText(wish, ""); return 0; }

        // Started from the downloads folder although it is installed: the newer of the two goes on from its own place
        if (engine.Configured && !Engine.Same(Engine.Self, engine.InstalledExe)) {
            engine.PutSelf();
            single.Dispose();
            Engine.Launch(engine.InstalledExe, "--restarted");
            return 0;
        }
        File.Delete(wish);
        Process.GetCurrentProcess().PriorityClass = ProcessPriorityClass.BelowNormal; // the game comes first, WoWSims inherits this
        engine.Load();
        return AppBuilder.Configure(() => new CompanionApp(engine, single, wish, !engine.Configured || !tray))
            .UseAvaloniaNative().UseSkia().With(new MacOSPlatformOptions { ShowInDock = false })
            .StartWithClassicDesktopLifetime(args, ShutdownMode.OnExplicitShutdown);
    }

    public static Stream Resource(string name) { return Assembly.GetExecutingAssembly().GetManifestResourceStream(name); }
}

class CompanionApp : Application {
    readonly Engine engine;
    readonly IDisposable single;
    readonly string wish;
    readonly bool open;

    public CompanionApp() { } // for the pictures of the window
    public CompanionApp(Engine engine, IDisposable single, string wish, bool open) { this.engine = engine; this.single = single; this.wish = wish; this.open = open; }

    public override void Initialize() {
        Name = "Consumates Companion";
        RequestedThemeVariant = ThemeVariant.Dark;
        var theme = new FluentTheme();
        theme.Palettes[ThemeVariant.Dark] = new ColorPaletteResources { Accent = Color.Parse("#dca77f"), RegionColor = Color.Parse("#111111") };
        Styles.Add(theme);
        // dark text on the light accent
        foreach (var state in new[] { "", "PointerOver", "Pressed" }) Resources["AccentButtonForeground" + state] = Brush.Parse("#111111");
    }

    public override void OnFrameworkInitializationCompleted() {
        var desktop = ApplicationLifetime as IClassicDesktopStyleApplicationLifetime;
        if (desktop != null && engine != null) Start(desktop);
        base.OnFrameworkInitializationCompleted();
    }

    void Start(IClassicDesktopStyleApplicationLifetime desktop) {
        var window = new CompanionWindow(engine);
        Action byHand = () => { engine.Manual = true; window.Open(); };
        Tray(desktop, window);
        engine.Restart += () => Dispatcher.UIThread.Post(() => {
            single.Dispose();
            Engine.Launch(engine.InstalledExe, "--restarted --tray" + (engine.Manual ? " --stay" : ""));
            desktop.Shutdown();
        });
        engine.Finished += () => Dispatcher.UIThread.Post(() => { if (!window.IsVisible && engine.MayClose) desktop.Shutdown(); });
        // a click on the app while it runs, and a second copy of it
        var activatable = TryGetFeature(typeof(IActivatableLifetime)) as IActivatableLifetime;
        if (activatable != null) activatable.Activated += (s, e) => { if (e.Kind == ActivationKind.Reopen) byHand(); };
        DispatcherTimer.Run(() => {
            if (File.Exists(wish)) { File.Delete(wish); byHand(); }
            return true;
        }, TimeSpan.FromSeconds(1));
        if (engine.Configured) engine.StartWatcher();
        if (open) window.Open();
        engine.Run();
    }

    void Tray(IClassicDesktopStyleApplicationLifetime desktop, CompanionWindow window) {
        var state = new NativeMenuItem("Checking") { IsEnabled = false };
        Func<string, Action, NativeMenuItem> item = (text, click) => { var i = new NativeMenuItem(text); i.Click += (s, e) => click(); return i; };
        var menu = new NativeMenu();
        foreach (var i in new NativeMenuItemBase[] { state, new NativeMenuItemSeparator(), item("Open", window.Open), item("Check for updates", engine.CheckNow),
            item("Sim again", engine.SimAgain), new NativeMenuItemSeparator(), item("Quit", () => desktop.Shutdown()) }) menu.Add(i);
        var icon = new TrayIcon { Icon = new WindowIcon(Program.Resource("companion.ico")), ToolTipText = "Consumates Companion", Menu = menu, IsVisible = true };
        TrayIcon.SetIcons(this, new TrayIcons { icon });
        engine.Notice += (title, text) => { try { Engine.Notify(title, text); } catch (Exception) { } }; // only a hint
        engine.Changed += () => Dispatcher.UIThread.Post(() => {
            state.Header = !engine.Configured ? "Not set up yet" : engine.Simming != null ? "Simming " + engine.Simming : engine.Checked == null ? "Checking"
                : engine.Attention ? "Something is missing" : "Everything up to date";
        });
    }
}

class CompanionWindow : Window {
    public enum Page { Setup, Work, Main, Changes }

    // EllesmereUI's near black for menus and popups, its greys, and its accent on Forever
    static readonly IBrush Back = Brush.Parse("#111111"), Line = Brush.Parse("#242424"), Text_ = Brush.Parse("#eeeeee"), Dim = Brush.Parse("#979797"),
        Accent = Brush.Parse("#dca77f"), Good = Brush.Parse("#6fce93"), Warn = Brush.Parse("#ffc46b");

    readonly Engine engine;
    readonly StackPanel body = new StackPanel { Margin = new Thickness(16, 14, 16, 0) }, bottom = new StackPanel { Margin = new Thickness(16, 0, 16, 16) };
    readonly ScrollViewer scroll = new ScrollViewer();
    Page page;
    // what is ticked on the setup page; nothing of it counts before Install
    bool[] addons;
    bool sim, close, mayDownload;
    string root, start, problem;

    public CompanionWindow() : this(new Engine()) { }
    public CompanionWindow(Engine engine) {
        this.engine = engine;
        Title = "Consumates Companion";
        Width = 440;
        MaxHeight = 900;
        SizeToContent = SizeToContent.Height;
        CanResize = false;
        WindowStartupLocation = WindowStartupLocation.CenterScreen;
        Background = Back;
        Foreground = Text_;
        FontSize = 14;

        var all = new DockPanel();
        DockPanel.SetDock(bottom, Dock.Bottom);
        all.Children.Add(bottom);
        scroll.Content = body;
        all.Children.Add(scroll);
        Content = all;

        Closing += (s, e) => { if (e.CloseReason == WindowCloseReason.WindowClosing) { e.Cancel = true; Hide(); } };
        KeyDown += (s, e) => { if (e.Key == Key.Escape || e.Key == Key.W && e.KeyModifiers == KeyModifiers.Meta) Hide(); };
        engine.Changed += () => Dispatcher.UIThread.Post(() => { if (IsVisible) Draw(); });
        if (engine.Configured) page = Page.Main; else ToSetup();
    }

    public void Open() {
        if (!IsVisible && page != Page.Setup) page = Page.Main;
        Draw();
        Show();
        WindowState = WindowState.Normal;
        Activate();
    }

    public void ToSetup() {
        page = Page.Setup;
        root = engine.Root;
        addons = engine.AddOns.Select(a => engine.Chosen.Contains(a.Name)).ToArray();
        sim = engine.UseSim;
        start = engine.Configured ? Engine.Autostart : "--watch";
        close = engine.CloseWithWow;
    }

    // ---------------------------------------------------------------- pieces

    void Heading(string text) {
        body.Children.Add(new TextBlock { Text = text, Foreground = Dim, FontSize = 12, FontWeight = FontWeight.SemiBold, Margin = new Thickness(0, body.Children.Count == 0 ? 0 : 16, 0, 4) });
    }

    static TextBlock Status(string text, IBrush color) { return new TextBlock { Text = text, Foreground = color, VerticalAlignment = VerticalAlignment.Center }; }

    Button Act(string text, Action click, bool main = false) {
        var b = new Button { Content = text, VerticalAlignment = VerticalAlignment.Center, HorizontalContentAlignment = HorizontalAlignment.Center, Tag = text };
        if (main) b.Classes.Add("accent");
        b.Click += (s, e) => click();
        return b;
    }

    CheckBox Tick(string name, bool on, Action<bool> set) {
        var c = new CheckBox { IsChecked = on, VerticalAlignment = VerticalAlignment.Center, MinWidth = 0, MinHeight = 0, Padding = new Thickness(0), Margin = new Thickness(0, 0, 10, 0), Tag = "tick " + name };
        AutomationProperties.SetName(c, name);
        c.Click += (s, e) => set(c.IsChecked == true);
        return c;
    }

    static void Clicks(Control label, CheckBox tick) {
        label.PointerReleased += (s, e) => {
            tick.IsChecked = tick.IsChecked != true;
            tick.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
        };
    }

    // Short ticks next to each other: name for screen readers, label, tip, state, what a click does
    StackPanel Ticks(params (string name, string label, string tip, bool on, Action<bool> set)[] all) {
        var line = new StackPanel { Orientation = Orientation.Horizontal };
        foreach (var t in all) {
            var tick = Tick(t.name, t.on, t.set);
            tick.Margin = new Thickness(16, 0, 7, 0);
            var label = new TextBlock { Text = t.label, Background = Brushes.Transparent, VerticalAlignment = VerticalAlignment.Center };
            ToolTip.SetTip(label, t.tip);
            ToolTip.SetTip(tick, t.tip);
            Clicks(label, tick);
            line.Children.Add(tick);
            line.Children.Add(label);
        }
        return line;
    }

    void Row(string title, string sub, Control right = null, Control left = null, IBrush color = null, int percent = -1) {
        var row = new DockPanel();
        if (left != null) { DockPanel.SetDock(left, Dock.Left); row.Children.Add(left); }
        if (right != null) { DockPanel.SetDock(right, Dock.Right); right.Margin = new Thickness(10, 0, 0, 0); row.Children.Add(right); }
        var text = new StackPanel { VerticalAlignment = VerticalAlignment.Center, Background = Brushes.Transparent };
        text.Children.Add(new TextBlock { Text = title, Foreground = color ?? Text_, TextWrapping = TextWrapping.Wrap });
        if (sub != null) text.Children.Add(new TextBlock { Text = sub, Foreground = Dim, FontSize = 12, TextWrapping = TextWrapping.Wrap });
        if (percent >= 0) text.Children.Add(new ProgressBar { Value = percent, Foreground = Accent, Background = Line, MinHeight = 4, Height = 4, Margin = new Thickness(0, 6, 0, 0) });
        row.Children.Add(text);
        var tick = left as CheckBox ?? right as CheckBox;
        if (tick != null) Clicks(text, tick);
        body.Children.Add(new Border { Child = row, BorderBrush = Line, BorderThickness = new Thickness(0, 0, 0, 1), Padding = new Thickness(0, 7, 0, 7) });
    }

    void Foot(string note, params Button[] buttons) {
        var foot = new DockPanel { Margin = new Thickness(0, 16, 0, 0) };
        foreach (var b in Enumerable.Reverse(buttons)) { DockPanel.SetDock(b, Dock.Right); b.Margin = new Thickness(8, 0, 0, 0); foot.Children.Add(b); }
        foot.Children.Add(new TextBlock { Text = problem ?? note, Foreground = problem != null ? Warn : Dim, FontSize = 12, TextWrapping = TextWrapping.Wrap, VerticalAlignment = VerticalAlignment.Center });
        bottom.Children.Add(foot);
    }

    // ---------------------------------------------------------------- pages

    public void Draw() {
        var focused = FocusManager == null ? null : FocusManager.GetFocusedElement() as Control;
        var tag = focused == null ? null : focused.Tag as string;
        body.Children.Clear();
        bottom.Children.Clear();
        scroll.MaxHeight = page == Page.Changes ? 460 : double.PositiveInfinity;
        if (page == Page.Setup) DrawSetup(); else if (page == Page.Work) DrawWork(); else if (page == Page.Changes) DrawChanges(); else DrawMain();
        if (tag != null && !Refocus(body, tag)) Refocus(bottom, tag);
    }

    static bool Refocus(Panel panel, string tag) {
        foreach (var child in panel.Children) {
            var e = child is Border ? ((Border)child).Child : child;
            if (e is Panel && Refocus((Panel)e, tag)) return true;
            if (e != null && e.Focusable && e.Tag as string == tag) return e.Focus();
        }
        return false;
    }

    public void Go(Page to) { page = to; problem = null; scroll.Offset = default(Vector); Draw(); }

    async void PickFolder() {
        var picked = await StorageProvider.OpenFolderPickerAsync(new FolderPickerOpenOptions { Title = "Pick the World of Warcraft folder" });
        if (picked.Count == 0) return;
        var found = Engine.ForeverFolder(picked[0].TryGetLocalPath());
        problem = found == null ? "There is no WoW Forever in that folder. It is the one with the folder _forever_ in it." : null;
        if (found != null) root = found;
        Draw();
    }

    void SignIn() {
        problem = null;
        if (!engine.HasGh) {
            if (root == null && engine.Root == null) { problem = "Choose the World of Warcraft folder first."; Draw(); return; }
            if (!mayDownload) {
                mayDownload = true;
                problem = "Signing in uses GitHub's own tool (gh, 15 MB, from github.com/cli/cli, checksum verified). Click again to download it.";
                Draw();
                return;
            }
            if (page == Page.Setup) engine.Root = root;
        }
        engine.SignIn();
    }

    Control SignInState() {
        if (engine.SignInText != null) return Status("Waiting", Dim);
        return engine.SignedIn ? (Control)Status("Signed in", Good) : Act("Sign in to GitHub", SignIn);
    }

    void DrawSetup() {
        if (!engine.Configured) {
            body.Children.Add(new TextBlock { Text = "One-time setup", FontSize = 18, FontWeight = FontWeight.SemiBold });
            body.Children.Add(new TextBlock { Text = "Tick what you want and click Install. The companion puts it into your game and keeps it up to date from then on. You can change all of this later in Settings.",
                Foreground = Dim, TextWrapping = TextWrapping.Wrap, Margin = new Thickness(0, 4, 0, 0) });
        }
        Heading("World of Warcraft: Forever");
        if (root == null) Row("Not found", "Pick the World of Warcraft folder", Act("Choose folder", PickFolder, true), null, Warn);
        else Row(root, root != engine.Root ? "Chosen by you" : engine.Configured ? "In use" : "Found automatically", Act("Change", PickFolder));
        Heading("Add-ons to install and keep up to date");
        for (var n = 0; n < engine.AddOns.Length; n++) {
            var i = n;
            var a = engine.AddOns[i];
            var sub = a.Private && engine.SignInText != null ? engine.SignInText : a.Private && a.NeedsLogin && a.Problem != null && !engine.SignedIn ? a.Problem
                : "github.com/" + a.Repo + (a.Private ? ", private" : "");
            Row(a.Name, sub, a.Private ? SignInState() : null, Tick(a.Name, addons[i], on => addons[i] = on));
        }
        Heading("Sim for your real gear");
        Row("WoWSims Forever " + Engine.SimVersion, "github.com/wowsims/forever, 10 MB, checksum verified", null, Tick("WoWSims Forever", sim, on => sim = on));
        Heading("This companion");
        Row("Start with", null, Ticks(
            ("Start with WoW", "WoW", "Opens in the menu bar when WoW Forever starts", start == "--watch", on => { start = on ? "--watch" : ""; Draw(); }),
            ("Start with macOS", "macOS", "Always there, in the menu bar", start == "--tray", on => { start = on ? "--tray" : ""; Draw(); })));
        Row("Close with", close && start == "--tray" ? "Then it stays closed until you log in to macOS again or open it" : null, Ticks(
            ("Close with WoW", "WoW", "Finishes its work first. Opened by hand, it stays open", close, on => { close = on; Draw(); })));
        var install = Act(engine.Configured ? "Save" : "Install", Install, true);
        install.IsEnabled = root != null;
        Foot(engine.Configured ? "" : "Nothing is changed before you click Install.", install);
    }

    void Install() {
        engine.Root = root;
        engine.Chosen = new HashSet<string>(engine.AddOns.Where((a, i) => addons[i]).Select(a => a.Name));
        engine.UseSim = sim;
        engine.CloseWithWow = close;
        try { engine.Configure(start); } catch (Exception e) {
            problem = "Setting up did not work: " + e.Message;
            Draw();
            return;
        }
        engine.Checked = null;
        Go(Page.Work);
    }

    void DrawWork() {
        Heading("Installing");
        foreach (var a in engine.AddOns.Where(x => engine.Chosen.Contains(x.Name))) {
            var have = engine.Installed(a.Name);
            if (a.Percent >= 0) Row(a.Name, "Downloading", Status(a.Percent + "%", Dim), null, null, a.Percent);
            else if (a.Problem != null) Row(a.Name, a.Private && engine.SignInText != null ? engine.SignInText : a.Problem, a.NeedsLogin && engine.SignInText == null ? (Control)Act("Sign in to GitHub", SignIn) : have == null ? Status("Open", Warn) : Status("Installed", Dim));
            else if (engine.Checked == null) Row(a.Name, "Checking", Status("Waiting", Dim));
            else Row(a.Name + " " + have, "Installed", Status("Done", Good));
        }
        if (engine.UseSim) {
            var name = "WoWSims Forever " + Engine.SimVersion;
            if (engine.SimReady) Row(name, "Installed", Status("Done", Good));
            else if (engine.SimPercent >= 0) Row(name, "Downloading", Status(engine.SimPercent + "%", Dim), null, null, engine.SimPercent);
            else if (engine.SimProblem != null) Row(name, engine.SimProblem, Status("Failed", Warn));
            else Row(name, "Checking", Status("Waiting", Dim));
        }
        Foot("", Act("Continue", () => Go(Page.Main), engine.Checked != null));
    }

    static string Ago(DateTime? t) {
        if (t == null) return "Checking now";
        var minutes = (int)(DateTime.Now - t.Value).TotalMinutes;
        return minutes < 1 ? "Checked just now" : minutes < 60 ? "Checked " + minutes + " min ago" : "Checked " + minutes / 60 + " h ago";
    }

    static string Day(DateTime t) { return (t.Date == DateTime.Today ? "today" : t.Date == DateTime.Today.AddDays(-1) ? "yesterday" : t.ToString("yyyy-MM-dd")) + t.ToString(" HH:mm"); }

    void DrawMain() {
        Heading("Add-ons");
        foreach (var a in engine.AddOns.Where(x => engine.Chosen.Contains(x.Name))) {
            var have = engine.Installed(a.Name);
            var title = have == null ? a.Name : a.Name + " " + have;
            if (a.Percent >= 0) Row(title, "Updating", Status(a.Percent + "%", Dim), null, null, a.Percent);
            else if (a.Private && engine.SignInText != null) Row(title, engine.SignInText, Status("Waiting", Dim));
            else if (a.NeedsLogin) Row(title, a.Problem, Act("Sign in to GitHub", SignIn));
            else if (a.Problem != null) Row(title, a.Problem, Status(have == null ? "Missing" : "Installed", have == null ? Warn : Dim));
            else if (engine.Checked == null) Row(title, Ago(null), Status("", Dim));
            else Row(title, Ago(engine.Checked), Status("Up to date", Good));
        }
        var needs = engine.Needs;
        if (needs.Count > 0) Heading("Also needed");
        if (needs.Count > 0 && needs.All(n => n.Installed)) Row(string.Join(", ", needs.Select(n => n.Title)), "Everything that is needed is there", Status("Installed", Good));
        else foreach (var n in needs) {
            var url = n.Url;
            Row(n.Title, n.Why, n.Installed ? Status("Installed", Good) : url != null ? (Control)Act("Open CurseForge", () => Engine.OpenUrl(url), true) : Status("Missing", Warn));
        }
        if (engine.UseSim) {
            Heading("Sim");
            var results = engine.Results();
            foreach (var r in results) {
                var spec = r.Spec.Substring(0, 1) + r.Spec.Substring(1).ToLowerInvariant();
                Row(r.Name, spec + (r.Level < 60 ? ", level " + r.Level + " simmed as 60" : "") + (r.At == null ? "" : ", " + Day(r.At.Value)), Status(engine.Simming == r.Name ? "Simming" : r.Dps, Dim));
            }
            if (engine.Simming != null && results.All(r => r.Name != engine.Simming)) Row(engine.Simming, "Takes about a minute", Status("Simming", Dim));
            else if (!engine.SimReady) Row("WoWSims Forever " + Engine.SimVersion, engine.SimProblem ?? "Downloading", Status(engine.SimPercent < 0 ? "" : engine.SimPercent + "%", Dim), null, null, engine.SimPercent);
            else if (results.Count == 0 && engine.Simming == null) Row("No gear from the game yet", "Log in with your raider, then /reload. It starts by itself", Status("Waiting", Dim));
        }
        var check = Act(engine.Checking ? "Checking" : "Check now", engine.CheckNow);
        check.IsEnabled = !engine.Checking;
        check.MinWidth = 94; // the same for both texts
        Foot((engine.Checking ? engine.Simming != null ? "After the sim" : "Checking" : "Checked " + (engine.Checked ?? DateTime.Now).ToString("HH:mm:ss")) + "\nVersion " + Engine.Version.ToString(3),
            Act("Changelog", () => Go(Page.Changes)), Act("Settings", () => { ToSetup(); Go(Page.Setup); }), check);
    }

    void DrawChanges() {
        string version = null;
        Func<string, string> here = text => text.Replace("Windows", "macOS").Replace("in the tray", "in the menu bar");
        foreach (var c in Change.Log) {
            if (c.Version != version) Heading(version = c.Version);
            var key = c.Key;
            Row(here(c.Title), here(c.Text), key == null ? null : Tick(here(c.Title), engine.Setting(key), on => { Set(key, on); Draw(); }));
        }
        Foot("Ticks here count at once.", Act("Back", () => Go(Page.Main), true));
    }

    void Set(string key, bool on) {
        problem = null;
        try { engine.Switch(key, on); } catch (Exception e) { problem = "Changing this did not work: " + e.Message; }
    }
}
