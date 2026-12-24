using System;
using System.IO;
using System.Net.Http;
using System.Threading.Tasks;
using DeskKitty.Core;

namespace DeskKitty;

/// <summary>Weather and contribution data. Requests start only after the user picks a city or account.</summary>
internal sealed class Online
{
    private static readonly HttpClient Client = Create();
    private DateTime weatherDue, weatherAt, gardenDue;
    private int weatherTurn, gardenTurn;
    private bool gardenBusy;
    private string day = "";

    public Conditions? Weather { get; private set; }
    public Garden? Garden { get; private set; }
    public bool GardenStale { get; private set; }
    public string WeatherTip { get; private set; } = "";
    public event Action? Changed;

    private static HttpClient Create()
    {
        var client = new HttpClient(new HttpClientHandler { UseCookies = false }) { Timeout = TimeSpan.FromSeconds(18), MaxResponseContentBufferSize = 4_000_000 };
        client.DefaultRequestHeaders.UserAgent.ParseAdd("DeskKitty/1.4");
        client.DefaultRequestHeaders.AcceptLanguage.ParseAdd("en-US");
        return client;
    }

    public Online()
    {
        if (Settings.Now.GitHubUser.Length > 0 && File.Exists(Store.At("garden.json")))
            Garden = Store.Load<Garden>("garden.json") is { Days.Count: > 0 } saved ? saved : null;
    }

    private static async Task<string?> Get(string url)
    {
        try { return await Client.GetStringAsync(url); }
        catch (Exception e) when (e is HttpRequestException or TaskCanceledException or InvalidOperationException) { return null; }
    }

    public void ResetWeather()
    {
        weatherTurn++;
        Weather = null;
        weatherDue = weatherAt = default;
        Changed?.Invoke();
        Refresh();
    }

    /// <summary>A late response must never be shown or cached as another account's graph.</summary>
    public void SelectAccount(string name)
    {
        gardenTurn++;
        Store.Delete("garden.json");
        Settings.Now.GitHubUser = name;
        Garden = null;
        GardenStale = gardenBusy = false;
        gardenDue = default;
        Changed?.Invoke();
    }

    public void Refresh(bool forceGarden = false)
    {
        var now = DateTime.Now;
        if (Settings.Now.Weather && now >= weatherDue && City.Find(Settings.Now.City) is { } city)
        {
            weatherDue = now.AddMinutes(5);
            _ = LoadWeather(city, weatherTurn);
        }
        if (Garden.Key(now) != day)
        {
            day = Garden.Key(now);
            gardenDue = default;
        }
        if (Settings.Now.Garden && Settings.Now.GitHubUser.Length > 0 && !gardenBusy && (forceGarden || now >= gardenDue))
        {
            gardenBusy = true;
            _ = LoadGarden(Settings.Now.GitHubUser, gardenTurn);
        }
    }

    private async Task LoadWeather(City city, int turn)
    {
        var next = await Get(city.Forecast) is { } json ? Conditions.Parse(json) : null;
        if (turn != weatherTurn) return;
        if (next is not null)
        {
            Weather = next;
            weatherAt = DateTime.Now;
            weatherDue = weatherAt.AddMinutes(15);
            WeatherTip = $"{city.Name} · Open-Meteo · {weatherAt:HH:mm} 업데이트";
        }
        else if (DateTime.Now - weatherAt > TimeSpan.FromHours(1)) Weather = null;
        Changed?.Invoke();
    }

    private async Task LoadGarden(string account, int turn)
    {
        var html = await Get($"https://github.com/users/{account}/contributions");
        var next = html is null ? null : await Task.Run(() => Garden.Parse(html));
        if (turn != gardenTurn) return;
        gardenBusy = false;
        gardenDue = DateTime.Now.AddMinutes(next is null ? 5 : 15);
        GardenStale = next is null;
        if (next is not null)
        {
            Garden = next;
            Store.Save("garden.json", next);
        }
        Changed?.Invoke();
    }

    public void Show(Conditions weather, Garden garden) => (Weather, Garden) = (weather, garden);
}
