using System.Globalization;

namespace DeskKitty.Core;

public enum Pressure { Normal, Warning, Critical, Unavailable }

public sealed record MemoryLoad(ulong Total, ulong Free, ulong Committed, ulong CommitLimit, bool? Low)
{
    public double Percent => Total == 0 ? 0 : 100.0 * (Total - Free) / Total;

    /// <summary>
    /// Windows has no equivalent of the macOS pressure level. Use the system's own low-memory
    /// signal, then how close physical memory and the commit charge are to their limits.
    /// </summary>
    public Pressure Pressure
    {
        get
        {
            if (Total == 0 || CommitLimit == 0) return Pressure.Unavailable;
            var commit = 100.0 * Committed / CommitLimit;
            if (Low == true || commit >= 95) return Pressure.Critical;
            return Percent >= 88 || commit >= 85 ? Pressure.Warning : Pressure.Normal;
        }
    }

    public string Details
    {
        get
        {
            static string Gb(ulong bytes) => (bytes / 1073741824.0).ToString("0.0", CultureInfo.InvariantCulture);
            return $"메모리 상태   {Pressure}\n사용 중   {Gb(Total - Free)} / {Gb(Total)} GB\n커밋됨   {Gb(Committed)} / {Gb(CommitLimit)} GB";
        }
    }
}
