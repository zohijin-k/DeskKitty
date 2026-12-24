using System;
using System.IO;
using System.Media;

namespace DeskKitty;

/// <summary>Two short bell sounds generated in memory, so no sound file or system theme is needed.</summary>
internal static class Chime
{
    private static readonly byte[] Rest = Bell([1046.5, 1568], 1.3), Focus = Bell([784, 1174.7, 1568], 0.9);
    private static SoundPlayer? player;

    public static void Play(bool rest)
    {
        player?.Stop();
        player = new(new MemoryStream(rest ? Rest : Focus));
        try { player.Play(); } catch (Exception e) when (e is InvalidOperationException or IOException) { }
    }

    public static byte[] Bell(double[] notes, double seconds)
    {
        const int rate = 44100;
        var count = (int)(rate * (seconds + 0.14 * notes.Length));
        using var stream = new MemoryStream();
        using var w = new BinaryWriter(stream);
        w.Write("RIFF"u8);
        w.Write(36 + count * 2);
        w.Write("WAVEfmt "u8);
        w.Write(16);
        w.Write((short)1);
        w.Write((short)1);
        w.Write(rate);
        w.Write(rate * 2);
        w.Write((short)2);
        w.Write((short)16);
        w.Write("data"u8);
        w.Write(count * 2);
        for (var i = 0; i < count; i++)
        {
            double sum = 0;
            for (var n = 0; n < notes.Length; n++)
            {
                var t = (double)i / rate - 0.14 * n;
                if (t < 0) continue;
                var envelope = Math.Min(1, t / 0.004) * Math.Exp(-t * 4.6 / seconds);
                sum += envelope * (Math.Sin(2 * Math.PI * notes[n] * t) + 0.28 * Math.Sin(2 * Math.PI * notes[n] * 2.76 * t) * Math.Exp(-t * 6));
            }
            var fade = Math.Min(1, (count - i) / (rate * 0.05));
            w.Write((short)(Math.Clamp(sum * fade * 0.17, -1, 1) * short.MaxValue));
        }
        w.Flush();
        return stream.ToArray();
    }
}
