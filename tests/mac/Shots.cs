// Pictures of every page, and the setup for live.sh. Built into the app in place of its own Main.
using System;
using System.Collections.Generic;
using System.IO;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Headless;
using Avalonia.Threading;

static class Shots {
    static void Shot(string dir, string name, Engine e, CompanionWindow.Page page) {
        var w = new CompanionWindow(e);
        if (page == CompanionWindow.Page.Setup) w.ToSetup();
        w.Go(page);
        w.Show();
        Dispatcher.UIThread.RunJobs();
        w.CaptureRenderedFrame().Save(Path.Combine(dir, name + ".png"));
    }

    [STAThread]
    static int Main(string[] a) {
        var e = new Engine();
        if (a[0] == "setup") { // what a click on Install does
            e.FindRoot();
            Console.WriteLine("found " + e.Root);
            e.Chosen = new HashSet<string> { "Consumates" };
            e.Configure("--watch");
            return Engine.Autostart == "--watch" ? 0 : 1;
        }
        AppBuilder.Configure<CompanionApp>().UseSkia().UseHeadless(new AvaloniaHeadlessPlatformOptions { UseHeadlessDrawing = false }).SetupWithoutStarting();
        e.Root = "/Applications/World of Warcraft/_forever_";
        Shot(a[0], "1-setup", e, CompanionWindow.Page.Setup);
        e.Root = null;
        Shot(a[0], "2-not-found", e, CompanionWindow.Page.Setup);
        e.Root = a[1];
        e.Load();
        e.Chosen = new HashSet<string> { "Consumates", "Oathbreaker" };
        e.Checked = DateTime.Now;
        e.AddOns[1].NeedsLogin = true; e.AddOns[1].Problem = "Needs a GitHub sign-in";
        e.Needs = new List<Need> { new Need { Title = "EllesmereUI", Why = "Required by Consumates", Installed = true }, new Need { Title = "Auctionator", Why = "For prices and auction house search", Url = "x" } };
        Shot(a[0], "3-main", e, CompanionWindow.Page.Main);
        Shot(a[0], "4-changelog", e, CompanionWindow.Page.Changes);
        return 0;
    }
}
