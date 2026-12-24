using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using DeskKitty.Core;
using Microsoft.Win32;

namespace DeskKitty;

/// <summary>Explorer integration: opening items, icons, folder identity and the Recycle Bin.</summary>
internal static class Shell
{
    public static readonly string Desktop = Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory);
    public static readonly string Home = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
    public static string Downloads => Path.Combine(Home, "Downloads");

    public static bool Open(string target, string? arguments = null, string? directory = null)
    {
        try
        {
            using var process = Process.Start(new ProcessStartInfo(target)
            {
                UseShellExecute = true, Arguments = arguments ?? "", WorkingDirectory = directory ?? "",
            });
            return true;
        }
        catch (Exception e) when (e is Win32Exception or FileNotFoundException or InvalidOperationException or PlatformNotSupportedException)
        {
            System.Media.SystemSounds.Beep.Play();
            return false;
        }
    }

    /// <summary>Open an app protocol only when something handles it. Otherwise Windows shows a Store prompt.</summary>
    public static bool HasProtocol(string scheme)
    {
        uint length = 0;
        // ASSOCF_IS_PROTOCOL with ASSOCSTR_FRIENDLYAPPNAME also covers packaged apps.
        return Native.AssocQueryStringW(0x1000, 4, scheme, null, null, ref length) == 1 && length > 1
            && Registry.ClassesRoot.OpenSubKey(scheme) is not null;
    }

    public static string? VsCode => new[]
    {
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), @"Programs\Microsoft VS Code\Code.exe"),
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), @"Microsoft VS Code\Code.exe"),
    }.FirstOrDefault(File.Exists);

    // Icons

    private static readonly Dictionary<(string, int), ImageSource?> Icons = [];

    /// <summary>A plain folder icon, taken from the app's own data folder.</summary>
    public static ImageSource? FolderIcon(int size)
    {
        Directory.CreateDirectory(Store.Folder);
        return Icon(Store.Folder, size);
    }

    public static ImageSource? Icon(string path, int size)
    {
        if (Icons.TryGetValue((path, size), out var known)) return known;
        return Icons[(path, size)] = Load(path, size);
    }

    private static BitmapSource? Load(string path, int size)
    {
        var iid = typeof(Native.IShellItemImageFactory).GUID;
        if (Native.SHCreateItemFromParsingName(path, 0, ref iid, out var item) != 0) return null;
        nint bitmap = 0;
        var dc = Native.GetDC(0);
        try
        {
            if (item.GetImage(new() { Width = size, Height = size }, 0x4, out bitmap) != 0) return null; // SIIGBF_ICONONLY
            if (Native.GetObjectW(bitmap, Marshal.SizeOf<Native.BITMAP>(), out var info) == 0) return null;
            var (w, h) = (info.bmWidth, Math.Abs(info.bmHeight));
            var bits = new byte[w * h * 4];
            var header = new Native.BITMAPINFOHEADER
            {
                biSize = (uint)Marshal.SizeOf<Native.BITMAPINFOHEADER>(), biWidth = w, biHeight = -h, biPlanes = 1, biBitCount = 32,
            };
            if (Native.GetDIBits(dc, bitmap, 0, (uint)h, bits, ref header, 0) == 0) return null;
            // Icons from old executables have no alpha channel at all.
            var opaque = true;
            for (var i = 3; i < bits.Length; i += 4) if (bits[i] != 0) { opaque = false; break; }
            var image = BitmapSource.Create(w, h, 96, 96, opaque ? PixelFormats.Bgr32 : PixelFormats.Pbgra32, null, bits, w * 4);
            image.Freeze();
            return image;
        }
        finally
        {
            if (bitmap != 0) Native.DeleteObject(bitmap);
            Native.ReleaseDC(0, dc);
            Marshal.ReleaseComObject(item);
        }
    }

    // Recycle Bin

    /// <summary>
    /// Only fixed drives have a Recycle Bin. If Windows still cannot recycle the folder, it asks
    /// before deleting anything permanently.
    /// </summary>
    public static bool CanRecycle(string path)
    {
        try { return Path.GetPathRoot(path) is { Length: 3 } root && new DriveInfo(root).DriveType == DriveType.Fixed; }
        catch (ArgumentException) { return false; }
    }

    public static bool Recycle(string path, nint owner)
    {
        const ushort allowUndo = 0x40, noConfirmation = 0x10, warnBeforeDelete = 0x4000;
        var op = new Native.SHFILEOPSTRUCT
        {
            hwnd = owner, wFunc = 3, pFrom = path + "\0\0", fFlags = allowUndo | noConfirmation | warnBeforeDelete,
        };
        return Native.SHFileOperationW(ref op) == 0 && !op.fAnyOperationsAborted && !Directory.Exists(path);
    }
}

/// <summary>Folders are recognised by volume and file ID, so renaming or moving does not lose them.</summary>
internal sealed class FolderAccess : IFolderAccess
{
    public static readonly FolderAccess Shared = new();
    private const uint Share = 7, Existing = 3, NoFollow = 0x02000000 | 0x00200000; // backup semantics, open reparse point
    private const uint ReadAttributes = 0x80, WriteAttributes = 0x100;

    private static Microsoft.Win32.SafeHandles.SafeFileHandle Open(string path, uint access) =>
        Native.CreateFileW(path, access, Share, 0, Existing, NoFollow, 0);

    private static string? Identity(Microsoft.Win32.SafeHandles.SafeFileHandle handle, out uint attributes)
    {
        attributes = 0;
        if (handle.IsInvalid
            || !Native.GetFileInformationByHandleEx(handle, 0, out Native.FILE_BASIC_INFO basic, Marshal.SizeOf<Native.FILE_BASIC_INFO>())
            || !Native.GetFileInformationByHandleEx(handle, 18, out Native.FILE_ID_INFO id, Marshal.SizeOf<Native.FILE_ID_INFO>()))
            return null;
        attributes = basic.Attributes;
        // OneDrive folders are reparse points too. Only links and mount points redirect elsewhere.
        if ((basic.Attributes & (uint)FileAttributes.Directory) == 0) return null;
        if (id is { Low: 0, High: 0 }) return null;
        return $"{id.Volume:x}-{id.High:x}-{id.Low:x}";
    }

    public string? Identity(string path)
    {
        if (new DirectoryInfo(path).LinkTarget is not null) return null;
        using var handle = Open(path, ReadAttributes);
        return Identity(handle, out _);
    }

    public bool IsHidden(string path) => Directory.Exists(path) && (File.GetAttributes(path) & FileAttributes.Hidden) != 0;

    public bool SetHidden(string path, string identity, bool hidden)
    {
        using var handle = Open(path, ReadAttributes | WriteAttributes);
        if (Identity(handle, out var attributes) != identity) return false;
        var info = new Native.FILE_BASIC_INFO
        {
            Attributes = hidden ? attributes | (uint)FileAttributes.Hidden : attributes & ~(uint)FileAttributes.Hidden,
        };
        if (info.Attributes == 0) info.Attributes = (uint)FileAttributes.Normal;
        return Native.SetFileInformationByHandle(handle, 0, ref info, Marshal.SizeOf<Native.FILE_BASIC_INFO>());
    }

    public IEnumerable<string> Folders(string root)
    {
        try { return Directory.GetDirectories(root); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return []; }
    }

    /// <summary>
    /// Find a folder after it was renamed or moved on the same drive. A different folder at the
    /// old path is never returned.
    /// </summary>
    public string? Locate(PinnedFolder pin)
    {
        if (pin.Identity is null) return Directory.Exists(pin.Path) ? pin.Path : null;
        if (Identity(pin.Path) == pin.Identity) return pin.Path;
        var parts = pin.Identity.Split('-');
        if (parts.Length != 3 || !Shell.CanRecycle(pin.Path)) return null;
        using var volume = Open(Path.GetPathRoot(pin.Path)!, ReadAttributes);
        if (volume.IsInvalid) return null;
        var id = new Native.FILE_ID_DESCRIPTOR
        {
            Size = (uint)Marshal.SizeOf<Native.FILE_ID_DESCRIPTOR>(), Type = 2,
            High = Convert.ToUInt64(parts[1], 16), Low = Convert.ToUInt64(parts[2], 16),
        };
        using var found = Native.OpenFileById(volume, ref id, ReadAttributes, Share, 0, NoFollow);
        if (found.IsInvalid) return null;
        var name = new StringBuilder(1024);
        var length = Native.GetFinalPathNameByHandleW(found, name, (uint)name.Capacity, 0);
        if (length == 0 || length >= name.Capacity) return null;
        var path = name.ToString();
        if (path.StartsWith(@"\\?\", StringComparison.Ordinal)) path = path[4..];
        if (path.Contains(@"\$Recycle.Bin\", StringComparison.OrdinalIgnoreCase)) return null;
        return Identity(path) == pin.Identity ? path : null;
    }
}
