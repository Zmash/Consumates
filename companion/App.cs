// The companion's face: one small window and the icon next to the clock.
using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Runtime.CompilerServices;
using System.Threading;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Markup;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using Forms = System.Windows.Forms;
using Gdi = System.Drawing;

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
            Forms.MessageBox.Show("Something went wrong:\n" + e.Message, "Consumates Companion");
            return 1;
        }
    }

    // On its own, so that the watcher never loads the window's libraries
    [MethodImpl(MethodImplOptions.NoInlining)]
    static int Show(Engine engine, string[] args) {
        var tray = args.Contains("--tray"); // nobody opened it by hand
        engine.Manual = !tray || args.Contains("--stay");

        // A second start only opens the window of the first
        var open = new EventWaitHandle(false, EventResetMode.AutoReset, "ConsumatesCompanionOpen");
        var single = new Mutex(false, "ConsumatesCompanion");
        bool mine;
        try { mine = single.WaitOne(args.Contains("--restarted") ? 15000 : tray ? 5000 : 0); } catch (AbandonedMutexException) { mine = true; }
        if (!mine) { if (!tray) open.Set(); return 0; }

        // Started from the downloads folder although it is installed: the newer of the two goes on from its own place
        if (engine.Configured && !Engine.Same(Engine.Self, engine.InstalledExe)) {
            engine.PutSelf();
            single.ReleaseMutex();
            Process.Start(engine.InstalledExe, "--restarted");
            return 0;
        }

        Process.GetCurrentProcess().PriorityClass = ProcessPriorityClass.BelowNormal; // the game comes first, WoWSims inherits this
        engine.Load();
        var app = new Application { ShutdownMode = ShutdownMode.OnExplicitShutdown };
        var window = new CompanionWindow(engine);
        using (new Tray(engine, window)) {
            engine.Restart += delegate {
                window.Dispatcher.BeginInvoke(new Action(delegate {
                    single.ReleaseMutex();
                    Process.Start(engine.InstalledExe, "--restarted --tray" + (engine.Manual ? " --stay" : ""));
                    app.Shutdown();
                }));
            };
            engine.Finished += delegate { window.Dispatcher.BeginInvoke(new Action(delegate { if (!window.IsVisible && engine.MayClose) app.Shutdown(); })); };
            if (engine.Configured) engine.StartWatcher();
            new Thread(delegate() { while (open.WaitOne()) { engine.Manual = true; window.Dispatcher.BeginInvoke(new Action(window.Open)); } }) { IsBackground = true }.Start();
            if (!engine.Configured || !tray) window.Open();
            engine.Run();
            app.Run();
        }
        return 0;
    }

    public static Stream Resource(string name) { return Assembly.GetExecutingAssembly().GetManifestResourceStream(name); }

    public static void Browse(string url) {
        try { Process.Start(url); } catch (System.ComponentModel.Win32Exception) { } // no browser set
    }
}

class CompanionWindow : Window {
    enum Page { Setup, Work, Main, Changes }

    // EllesmereUI's near black for menus and popups, its greys, and its accent on Forever
    static readonly Brush Back = Color("#111111"), Bar = Color("#0b0b0b"), Line = Color("#242424"), Text_ = Color("#eeeeee"), Dim = Color("#979797"),
        Accent = Color("#dca77f"), Good = Color("#6fce93"), Warn = Color("#ffc46b");
    const string Styles = @"<ResourceDictionary xmlns='http://schemas.microsoft.com/winfx/2006/xaml/presentation' xmlns:x='http://schemas.microsoft.com/winfx/2006/xaml'>
<Style x:Key='focus'><Setter Property='Control.Template'><Setter.Value><ControlTemplate><Rectangle Margin='-3' Stroke='#eeeeee' StrokeThickness='1' RadiusX='4' RadiusY='4'/></ControlTemplate></Setter.Value></Setter></Style>
<Style TargetType='Button'>
 <Setter Property='Background' Value='#1c1c1c'/><Setter Property='Foreground' Value='#eeeeee'/><Setter Property='BorderBrush' Value='#4a4a4a'/>
 <Setter Property='Padding' Value='12,6'/><Setter Property='Cursor' Value='Hand'/><Setter Property='FocusVisualStyle' Value='{StaticResource focus}'/>
 <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='Button'>
  <Border x:Name='b' Background='{TemplateBinding Background}' BorderBrush='{TemplateBinding BorderBrush}' BorderThickness='1' CornerRadius='3' Padding='{TemplateBinding Padding}'>
   <ContentPresenter HorizontalAlignment='Center' VerticalAlignment='Center'/></Border>
  <ControlTemplate.Triggers><Trigger Property='IsMouseOver' Value='True'><Setter TargetName='b' Property='BorderBrush' Value='#dca77f'/></Trigger>
   <Trigger Property='IsPressed' Value='True'><Setter TargetName='b' Property='Opacity' Value='0.8'/></Trigger>
   <Trigger Property='IsEnabled' Value='False'><Setter TargetName='b' Property='Opacity' Value='0.45'/></Trigger></ControlTemplate.Triggers>
 </ControlTemplate></Setter.Value></Setter></Style>
<Style x:Key='main' TargetType='Button' BasedOn='{StaticResource {x:Type Button}}'><Setter Property='Background' Value='#dca77f'/><Setter Property='Foreground' Value='#111111'/><Setter Property='BorderBrush' Value='#dca77f'/></Style>
<Style x:Key='bar' TargetType='Button'>
 <Setter Property='Foreground' Value='#aaaaaa'/><Setter Property='Width' Value='44'/><Setter Property='FontSize' Value='15'/><Setter Property='FocusVisualStyle' Value='{StaticResource focus}'/>
 <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='Button'><Border x:Name='b' Background='Transparent'><ContentPresenter HorizontalAlignment='Center' VerticalAlignment='Center'/></Border>
  <ControlTemplate.Triggers><Trigger Property='IsMouseOver' Value='True'><Setter TargetName='b' Property='Background' Value='#2a2a2a'/></Trigger></ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter></Style>
<Style TargetType='ScrollBar'>
 <Setter Property='Width' Value='8'/><Setter Property='MinWidth' Value='8'/>
 <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='ScrollBar'>
  <Track x:Name='PART_Track' IsDirectionReversed='True'><Track.Thumb><Thumb><Thumb.Template><ControlTemplate TargetType='Thumb'>
   <Border Background='#4a4a4a' CornerRadius='2' Margin='2,0'/></ControlTemplate></Thumb.Template></Thumb></Track.Thumb></Track>
 </ControlTemplate></Setter.Value></Setter></Style>
<Style TargetType='CheckBox'>
 <Setter Property='Cursor' Value='Hand'/><Setter Property='FocusVisualStyle' Value='{StaticResource focus}'/>
 <Setter Property='Template'><Setter.Value><ControlTemplate TargetType='CheckBox'>
  <Border x:Name='b' Width='17' Height='17' CornerRadius='2' BorderThickness='1' BorderBrush='#6e6e6e' Background='#111111'>
   <Path x:Name='tick' Visibility='Hidden' Data='M3,7.5 L6.5,11 L12.5,4' Stroke='#111111' StrokeThickness='2.2'/></Border>
  <ControlTemplate.Triggers><Trigger Property='IsChecked' Value='True'><Setter TargetName='b' Property='Background' Value='#dca77f'/><Setter TargetName='b' Property='BorderBrush' Value='#dca77f'/><Setter TargetName='tick' Property='Visibility' Value='Visible'/></Trigger></ControlTemplate.Triggers>
 </ControlTemplate></Setter.Value></Setter></Style>
</ResourceDictionary>";

    readonly Engine engine;
    readonly StackPanel body = new StackPanel { Margin = new Thickness(16, 14, 16, 0) }, bottom = new StackPanel { Margin = new Thickness(16, 0, 16, 16) };
    readonly ScrollViewer scroll = new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Focusable = false };
    Page page;
    // what is ticked on the setup page; nothing of it counts before Install
    bool[] addons;
    bool sim, close;
    string root, start;

    static Brush Color(string hex) { var b = (Brush)new BrushConverter().ConvertFromString(hex); b.Freeze(); return b; }

    public CompanionWindow(Engine engine) {
        this.engine = engine;
        Title = "Consumates Companion";
        Icon = BitmapFrame.Create(Program.Resource("companion.ico"), BitmapCreateOptions.None, BitmapCacheOption.OnLoad);
        Resources = (ResourceDictionary)XamlReader.Parse(Styles);
        Width = 440;
        MaxHeight = SystemParameters.WorkArea.Height;
        SizeToContent = SizeToContent.Height;
        WindowStyle = WindowStyle.None;
        ResizeMode = ResizeMode.CanMinimize;
        WindowStartupLocation = WindowStartupLocation.CenterScreen;
        Background = Back;
        Foreground = Text_;
        BorderBrush = Brushes.Black;
        BorderThickness = new Thickness(1);
        FontFamily = new FontFamily("Segoe UI");
        FontSize = 14;
        UseLayoutRounding = true;

        var bar = new DockPanel { Height = 34, Background = Bar };
        bar.MouseLeftButtonDown += delegate { DragMove(); };
        var close = new Button { Content = "×", ToolTip = "Close to tray", Style = (Style)Resources["bar"] };
        var minimize = new Button { Content = "–", ToolTip = "Minimize to tray", Style = (Style)Resources["bar"] };
        close.Click += delegate { Hide(); };
        minimize.Click += delegate { Hide(); };
        DockPanel.SetDock(close, Dock.Right);
        DockPanel.SetDock(minimize, Dock.Right);
        bar.Children.Add(close);
        bar.Children.Add(minimize);
        bar.Children.Add(new Image { Source = Icon, Width = 18, Height = 18, Margin = new Thickness(12, 0, 8, 0) });
        bar.Children.Add(new TextBlock { Text = Title, VerticalAlignment = VerticalAlignment.Center });

        var all = new DockPanel();
        DockPanel.SetDock(bar, Dock.Top);
        all.Children.Add(bar);
        DockPanel.SetDock(bottom, Dock.Bottom);
        all.Children.Add(bottom);
        scroll.Content = body;
        all.Children.Add(scroll);
        Content = all;

        Closing += delegate(object s, System.ComponentModel.CancelEventArgs e) { e.Cancel = true; Hide(); };
        KeyDown += delegate(object s, KeyEventArgs e) { if (e.Key == Key.Escape) Hide(); };
        engine.Changed += delegate { Dispatcher.BeginInvoke(new Action(delegate { if (IsVisible) Draw(); })); };
        if (engine.Configured) page = Page.Main; else ToSetup();
    }

    public void Open() {
        if (!IsVisible && page != Page.Setup) page = Page.Main;
        Draw();
        Show();
        WindowState = WindowState.Normal;
        Activate();
    }

    void ToSetup() {
        page = Page.Setup;
        root = engine.Root;
        addons = engine.AddOns.Select(a => engine.Chosen.Contains(a.Name)).ToArray();
        sim = engine.UseSim;
        start = engine.Configured ? Engine.Autostart : "--watch";
        close = engine.CloseWithWow;
    }

    // ---------------------------------------------------------------- pieces

    void Heading(string text) {
        body.Children.Add(new TextBlock { Text = text, Foreground = Dim, FontSize = 12, FontWeight = FontWeights.SemiBold, Margin = new Thickness(0, body.Children.Count == 0 ? 0 : 16, 0, 4) });
    }

    static TextBlock Status(string text, Brush color) { return new TextBlock { Text = text, Foreground = color, VerticalAlignment = VerticalAlignment.Center }; }

    Button Act(string text, Action click, bool main = false) {
        var b = new Button { Content = text, VerticalAlignment = VerticalAlignment.Center, Tag = text };
        if (main) b.Style = (Style)Resources["main"];
        b.Click += delegate { click(); };
        return b;
    }

    CheckBox Tick(string name, bool on, Action<bool> set) {
        var c = new CheckBox { IsChecked = on, VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(0, 0, 10, 0), Tag = "tick " + name };
        System.Windows.Automation.AutomationProperties.SetName(c, name);
        c.Click += delegate { set(c.IsChecked == true); };
        return c;
    }

    static void Clicks(UIElement label, CheckBox tick) {
        label.MouseLeftButtonUp += delegate {
            tick.IsChecked = tick.IsChecked != true;
            tick.RaiseEvent(new RoutedEventArgs(System.Windows.Controls.Primitives.ButtonBase.ClickEvent));
        };
    }

    // Short ticks next to each other: name for screen readers, label, tip, state, what a click does
    StackPanel Ticks(params Tuple<string, string, string, bool, Action<bool>>[] all) {
        var line = new StackPanel { Orientation = Orientation.Horizontal };
        foreach (var t in all) {
            var tick = Tick(t.Item1, t.Item4, t.Item5);
            tick.Margin = new Thickness(16, 0, 7, 0);
            var label = new TextBlock { Text = t.Item2, Background = Brushes.Transparent, VerticalAlignment = VerticalAlignment.Center };
            label.ToolTip = tick.ToolTip = t.Item3;
            Clicks(label, tick);
            line.Children.Add(tick);
            line.Children.Add(label);
        }
        return line;
    }

    void Row(string title, string sub, FrameworkElement right = null, FrameworkElement left = null, Brush color = null, int percent = -1) {
        var row = new DockPanel();
        if (left != null) { DockPanel.SetDock(left, Dock.Left); row.Children.Add(left); }
        if (right != null) { DockPanel.SetDock(right, Dock.Right); right.Margin = new Thickness(10, 0, 0, 0); row.Children.Add(right); }
        var text = new StackPanel { VerticalAlignment = VerticalAlignment.Center };
        text.Children.Add(new TextBlock { Text = title, Foreground = color ?? Text_, TextWrapping = TextWrapping.Wrap });
        if (sub != null) text.Children.Add(new TextBlock { Text = sub, Foreground = Dim, FontSize = 12, TextWrapping = TextWrapping.Wrap });
        if (percent >= 0) {
            var track = new Grid { Height = 4, Background = Line, Margin = new Thickness(0, 6, 0, 0) };
            track.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(percent, GridUnitType.Star) });
            track.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(100 - percent, GridUnitType.Star) });
            track.Children.Add(new Border { Background = Accent });
            text.Children.Add(track);
        }
        row.Children.Add(text);
        var tick = left as CheckBox ?? right as CheckBox;
        if (tick != null) Clicks(text, tick);
        body.Children.Add(new Border { Child = row, BorderBrush = Line, BorderThickness = new Thickness(0, 0, 0, 1), Padding = new Thickness(0, 7, 0, 7), Background = Brushes.Transparent });
    }

    void Foot(string note, params Button[] buttons) {
        var foot = new DockPanel { Margin = new Thickness(0, 16, 0, 0) };
        foreach (var b in buttons.Reverse()) { DockPanel.SetDock(b, Dock.Right); b.Margin = new Thickness(8, 0, 0, 0); foot.Children.Add(b); }
        foot.Children.Add(new TextBlock { Text = note, Foreground = Dim, FontSize = 12, TextWrapping = TextWrapping.Wrap, VerticalAlignment = VerticalAlignment.Center });
        bottom.Children.Add(foot);
    }

    // ---------------------------------------------------------------- pages

    public void Draw() {
        var focused = Keyboard.FocusedElement as FrameworkElement;
        var tag = focused == null ? null : focused.Tag as string;
        body.Children.Clear();
        bottom.Children.Clear();
        scroll.MaxHeight = page == Page.Changes ? 460 : double.PositiveInfinity;
        if (page == Page.Setup) DrawSetup(); else if (page == Page.Work) DrawWork(); else if (page == Page.Changes) DrawChanges(); else DrawMain();
        if (tag != null && !Refocus(body, tag)) Refocus(bottom, tag);
    }

    static bool Refocus(Panel panel, string tag) {
        foreach (var child in panel.Children) {
            var e = (child is Border ? ((Border)child).Child : child) as FrameworkElement;
            if (e is Panel && Refocus((Panel)e, tag)) return true;
            if (e is Control && e.Tag as string == tag) return e.Focus();
        }
        return false;
    }

    void Go(Page to) { page = to; scroll.ScrollToTop(); Draw(); }

    void PickFolder() {
        var dialog = new Microsoft.Win32.OpenFileDialog { Title = "Pick Wow.exe in the _forever_ folder", Filter = "World of Warcraft|Wow.exe" };
        if (dialog.ShowDialog(this) != true) return;
        var found = Engine.ForeverFolder(Path.GetDirectoryName(dialog.FileName));
        if (found == null) MessageBox.Show(this, "There is no WoW Forever next to that file. It is the Wow.exe in the folder _forever_.", Title);
        else root = found;
        Draw();
    }

    void SignIn() {
        if (!engine.HasGh) {
            if (root == null) { MessageBox.Show(this, "Choose the World of Warcraft folder first.", Title); return; }
            if (MessageBox.Show(this, "Signing in uses GitHub's own tool (gh, 15 MB, from github.com/cli/cli, checksum verified).\n\nDownload it now?", Title, MessageBoxButton.YesNo) != MessageBoxResult.Yes) return;
            engine.Root = root;
        }
        engine.SignIn();
    }

    FrameworkElement SignInState() {
        if (engine.SignInText != null) return Status("Waiting", Dim);
        return engine.SignedIn ? (FrameworkElement)Status("Signed in", Good) : Act("Sign in to GitHub", SignIn);
    }

    void DrawSetup() {
        if (!engine.Configured) {
            body.Children.Add(new TextBlock { Text = "One-time setup", FontSize = 18, FontWeight = FontWeights.SemiBold });
            body.Children.Add(new TextBlock { Text = "Tick what you want and click Install. The companion puts it into your game and keeps it up to date from then on. You can change all of this later in Settings.",
                Foreground = Dim, TextWrapping = TextWrapping.Wrap, Margin = new Thickness(0, 4, 0, 0) });
        }
        Heading("World of Warcraft: Forever");
        if (root == null) Row("Not found", "Pick the Wow.exe in the folder _forever_", Act("Choose folder", PickFolder, true), null, Warn);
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
            Tuple.Create<string, string, string, bool, Action<bool>>("Start with WoW", "WoW", "Opens in the tray when WoW Forever starts", start == "--watch", on => { start = on ? "--watch" : ""; Draw(); }),
            Tuple.Create<string, string, string, bool, Action<bool>>("Start with Windows", "Windows", "Always there, in the tray next to the clock", start == "--tray", on => { start = on ? "--tray" : ""; Draw(); })));
        Row("Close with", close && start == "--tray" ? "Then it stays closed until you log in to Windows again or open it" : null, Ticks(
            Tuple.Create<string, string, string, bool, Action<bool>>("Close with WoW", "WoW", "Finishes its work first. Opened by hand, it stays open", close, on => { close = on; Draw(); })));
        var install = Act(engine.Configured ? "Save" : "Install", Install, true);
        install.IsEnabled = root != null;
        Foot(engine.Configured ? "" : "Nothing is changed before you click Install.", install);
    }

    void Install() {
        engine.Root = root;
        engine.Chosen = new System.Collections.Generic.HashSet<string>(engine.AddOns.Where((a, i) => addons[i]).Select(a => a.Name));
        engine.UseSim = sim;
        engine.CloseWithWow = close;
        try { engine.Configure(start); } catch (Exception e) {
            MessageBox.Show(this, "Setting up did not work:\n" + e.Message, Title);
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
            else if (a.Problem != null) Row(a.Name, a.Private && engine.SignInText != null ? engine.SignInText : a.Problem, a.NeedsLogin && engine.SignInText == null ? (FrameworkElement)Act("Sign in to GitHub", SignIn) : have == null ? Status("Open", Warn) : Status("Installed", Dim));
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
            Row(n.Title, n.Why, n.Installed ? Status("Installed", Good) : url != null ? (FrameworkElement)Act("Open CurseForge", () => Program.Browse(url), true) : Status("Missing", Warn));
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
        Foot((engine.Checking ? engine.Simming != null ? "After the sim" : "Checking" : "Checked " + (engine.Checked ?? DateTime.Now).ToString("HH:mm:ss")) + "\nVersion " + Engine.Version.ToString(3), Act("Changelog", () => Go(Page.Changes)), Act("Settings", () => { ToSetup(); Go(Page.Setup); }), check);
    }

    void DrawChanges() {
        string version = null;
        foreach (var c in Change.Log) {
            if (c.Version != version) Heading(version = c.Version);
            var key = c.Key;
            Row(c.Title, c.Text, key == null ? null : Tick(c.Title, engine.Setting(key), on => { Set(key, on); Draw(); }));
        }
        Foot("Ticks here count at once.", Act("Back", () => Go(Page.Main), true));
    }

    void Set(string key, bool on) {
        try { engine.Switch(key, on); } catch (Exception e) { MessageBox.Show(this, "Changing this did not work:\n" + e.Message, Title); }
    }
}

class Tray : IDisposable {
    readonly Forms.NotifyIcon icon;
    readonly Gdi.Icon plain, dotted;

    public Tray(Engine engine, CompanionWindow window) {
        plain = new Gdi.Icon(Program.Resource("companion.ico"), Forms.SystemInformation.SmallIconSize);
        dotted = Dotted(plain);
        var state = new Forms.ToolStripMenuItem("Checking") { Enabled = false };
        var open = new Forms.ToolStripMenuItem("Open", null, delegate { window.Open(); });
        open.Font = new Gdi.Font(open.Font, Gdi.FontStyle.Bold);
        var menu = new Forms.ContextMenuStrip { Renderer = new Dark(), ShowImageMargin = false, ForeColor = Gdi.ColorTranslator.FromHtml("#eeeeee") };
        menu.Items.AddRange(new Forms.ToolStripItem[] {
            state, new Forms.ToolStripSeparator(), open,
            new Forms.ToolStripMenuItem("Check for updates", null, delegate { engine.CheckNow(); }),
            new Forms.ToolStripMenuItem("Sim again", null, delegate { engine.SimAgain(); }),
            new Forms.ToolStripSeparator(),
            new Forms.ToolStripMenuItem("Quit", null, delegate { Application.Current.Shutdown(); }),
        });
        foreach (Forms.ToolStripItem item in menu.Items) item.Padding = new Forms.Padding(4, 3, 4, 3);
        icon = new Forms.NotifyIcon { Icon = plain, Text = "Consumates Companion", ContextMenuStrip = menu, Visible = true };
        icon.MouseClick += delegate(object s, Forms.MouseEventArgs e) { if (e.Button == Forms.MouseButtons.Left) window.Open(); };
        icon.BalloonTipClicked += delegate { window.Open(); };

        engine.Notice += delegate(string title, string text) {
            window.Dispatcher.BeginInvoke(new Action(delegate { icon.ShowBalloonTip(5000, title, text, Forms.ToolTipIcon.None); }));
        };
        engine.Changed += delegate {
            window.Dispatcher.BeginInvoke(new Action(delegate {
                icon.Icon = engine.Attention ? dotted : plain;
                state.Text = !engine.Configured ? "Not set up yet" : engine.Simming != null ? "Simming " + engine.Simming : engine.Checked == null ? "Checking"
                    : engine.Attention ? "Something is missing" : "Everything up to date";
            }));
        };
    }

    static Gdi.Icon Dotted(Gdi.Icon plain) {
        var picture = plain.ToBitmap();
        using (var g = Gdi.Graphics.FromImage(picture))
        using (var yellow = new Gdi.SolidBrush(Gdi.ColorTranslator.FromHtml("#ffc46b"))) {
            g.SmoothingMode = Gdi.Drawing2D.SmoothingMode.AntiAlias;
            var size = picture.Width * 0.45f;
            g.FillEllipse(yellow, picture.Width - size - 0.5f, picture.Height - size - 0.5f, size, size);
        }
        return Gdi.Icon.FromHandle(picture.GetHicon()); // lives as long as the program
    }

    public void Dispose() { icon.Visible = false; icon.Dispose(); }

    class Dark : Forms.ToolStripProfessionalRenderer {
        public Dark() : base(new Colors()) { RoundedEdges = false; }
        protected override void OnRenderItemText(Forms.ToolStripItemTextRenderEventArgs e) {
            e.TextColor = Gdi.ColorTranslator.FromHtml(e.Item.Enabled ? "#eeeeee" : "#979797");
            if (e.Item.Enabled) { base.OnRenderItemText(e); return; }
            Forms.TextRenderer.DrawText(e.Graphics, e.Text, e.TextFont, e.TextRectangle, e.TextColor, e.TextFormat); // the base greys disabled text out
        }
    }

    class Colors : Forms.ProfessionalColorTable {
        static readonly Gdi.Color Ground = Gdi.ColorTranslator.FromHtml("#161616"), Edge = Gdi.ColorTranslator.FromHtml("#3c3c3c"), Hover = Gdi.ColorTranslator.FromHtml("#2a2a2a");
        public override Gdi.Color ToolStripDropDownBackground { get { return Ground; } }
        public override Gdi.Color MenuBorder { get { return Edge; } }
        public override Gdi.Color MenuItemBorder { get { return Hover; } }
        public override Gdi.Color MenuItemSelected { get { return Hover; } }
        public override Gdi.Color SeparatorDark { get { return Hover; } }
        public override Gdi.Color SeparatorLight { get { return Hover; } }
    }
}
