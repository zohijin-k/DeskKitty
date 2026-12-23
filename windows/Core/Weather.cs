using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text.Json;

namespace DeskKitty.Core;

/// <summary>Representative city centers. Selecting a city never requests a location permission.</summary>
public sealed record City(string Name, double Lat, double Lon)
{
    public static readonly City[] All =
    [
        new("서울", 37.57, 126.98), new("부산", 35.18, 129.08), new("인천", 37.46, 126.71),
        new("대구", 35.87, 128.60), new("대전", 36.35, 127.38), new("광주", 35.16, 126.85),
        new("울산", 35.54, 129.31), new("세종", 36.48, 127.29), new("수원", 37.26, 127.03),
        new("춘천", 37.88, 127.73), new("강릉", 37.75, 128.88), new("청주", 36.64, 127.49),
        new("천안", 36.82, 127.15), new("전주", 35.82, 127.15), new("목포", 34.81, 126.39),
        new("여수", 34.76, 127.66), new("포항", 36.02, 129.34), new("창원", 35.23, 128.68),
        new("제주", 33.50, 126.53),
    ];

    public static City? Find(string? name) => All.FirstOrDefault(c => c.Name == name);

    public string Forecast => string.Create(CultureInfo.InvariantCulture,
        $"https://api.open-meteo.com/v1/forecast?latitude={Lat}&longitude={Lon}"
        + $"&current=temperature_2m,weather_code,is_day&daily=temperature_2m_max,temperature_2m_min"
        + $"&timezone=auto&forecast_days=1");
}

public enum Sky { Clear, Partly, Cloudy, Fog, Drizzle, Rain, Snow, Thunder }

public sealed record Conditions(double Temperature, int Code, bool Day, double High, double Low)
{
    public (Sky Sky, string Name) Style => Code switch
    {
        0 => (Sky.Clear, "맑음"),
        1 or 2 => (Sky.Partly, "구름 조금"),
        3 => (Sky.Cloudy, "흐림"),
        45 or 48 => (Sky.Fog, "안개"),
        >= 51 and <= 57 => (Sky.Drizzle, "이슬비"),
        (>= 61 and <= 67) or (>= 80 and <= 82) => (Sky.Rain, "비"),
        (>= 71 and <= 77) or 85 or 86 => (Sky.Snow, "눈"),
        >= 95 and <= 99 => (Sky.Thunder, "뇌우"),
        _ => (Sky.Cloudy, "날씨"),
    };

    public static Conditions? Parse(string json)
    {
        try
        {
            using var doc = JsonDocument.Parse(json);
            var now = doc.RootElement.GetProperty("current");
            var daily = doc.RootElement.GetProperty("daily");
            return new(
                now.GetProperty("temperature_2m").GetDouble(), now.GetProperty("weather_code").GetInt32(),
                now.GetProperty("is_day").GetInt32() == 1,
                daily.GetProperty("temperature_2m_max")[0].GetDouble(),
                daily.GetProperty("temperature_2m_min")[0].GetDouble());
        }
        catch (System.Exception e) when (e is JsonException or KeyNotFoundException
            or System.InvalidOperationException or System.FormatException or System.IndexOutOfRangeException)
        {
            return null;
        }
    }
}
