using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using DeskKitty.Core;
using Microsoft.Win32;

namespace DeskKitty;

/// <summary>Folder shelf actions. Removing a shortcut and moving the real folder are separate commands.</summary>
internal sealed partial class Kitty
{
    private void WireFolders()
    {
        Shelf.Clicked = ChooseFolders;
        Shelf.Opened = e => Shell.Open(e.Path);
        Shelf.Removing = e => Menus.Open(Removal(e));
        Shelf.Context = e => Menus.Open(FolderContext(e));
        Shelf.Dropped = paths => Pin(paths);
    }

    private static int Capacity
    {
        get
        {
            var area = Displays.Primary.Work;
            return Math.Max(2, (int)Math.Min((area.W - 284) / 118, (area.H - 86) / 53));
        }
    }

    private void LoadFolders()
    {
        var found = new List<ShelfEntry>();
        var moved = false;
        foreach (var pin in S.Folders)
        {
            if (FolderAccess.Shared.Locate(pin) is not { } path) continue;
            if (path != pin.Path) (pin.Path, moved) = (path, true);
            found.Add(new(pin, path));
        }
        if (moved) Settings.Save();
        Shelf.Entries = [.. found.TakeLast(Capacity)];
    }

    private void RefreshFolders(bool force)
    {
        var before = Shelf.Entries;
        LoadFolders();
        if (force || !before.Select(e => e.Path).SequenceEqual(Shelf.Entries.Select(e => e.Path))) Apply();
    }

    private void SyncIcons() => journal.Sync(
        S.Shelf && S.HideOriginals ? Shelf.Entries.Select(e => e.Path) : [], Shell.Desktop);

    private void ChooseFolders()
    {
        var picker = new OpenFolderDialog { Title = "보관함에 폴더 추가", Multiselect = true, InitialDirectory = Shell.Desktop };
        if (picker.ShowDialog() != true || Pin(picker.FolderNames)) return;
        Sheet.Notice("추가할 새 폴더가 없습니다", "이미 등록된 폴더인지, 파일 탐색기에서 열 수 있는 폴더인지 확인해 주세요.");
    }

    public bool Pin(IEnumerable<string> paths)
    {
        var known = S.Folders.Select(FolderAccess.Shared.Locate).OfType<string>().ToHashSet(StringComparer.OrdinalIgnoreCase);
        var added = false;
        foreach (var raw in paths.Where(Directory.Exists))
        {
            var path = Path.TrimEndingDirectorySeparator(Path.GetFullPath(raw));
            if (!known.Add(path)) continue;
            S.Folders.Add(new() { Path = path, Identity = FolderAccess.Shared.Identity(path) });
            added = true;
        }
        if (!added) return false;
        Change(() => S.Shelf = true);
        return true;
    }

    public void Unpin(PinnedFolder pin) => Change(() => S.Folders.RemoveAll(f => f.Id == pin.Id));

    private IEnumerable<object> Removal(ShelfEntry e)
    {
        yield return Menus.Item("보관함에서만 빼기", () => Unpin(e.Pin));
        yield return Menus.Item("휴지통으로 이동…", () => Trash(e), enabled: e.Pin.Identity is not null && Shell.CanRecycle(e.Path));
    }

    private IEnumerable<object> FolderContext(ShelfEntry? e)
    {
        if (e is not null)
        {
            yield return Menus.Title(e.Name);
            yield return Menus.Item("파일 탐색기에서 열기", () => Shell.Open(e.Path));
            if (Shell.VsCode is { } code) yield return Menus.Item("VS Code에서 열기", () => Shell.Open(code, $"\"{e.Path}\""));
            yield return Menus.Item("경로 복사", () =>
            {
                try { Clipboard.SetText(e.Path); } catch (System.Runtime.InteropServices.COMException) { System.Media.SystemSounds.Beep.Play(); }
            });
            var children = FolderAccess.Shared.Folders(e.Path).Where(p => !FolderAccess.Shared.IsHidden(p)).Order(StringComparer.CurrentCultureIgnoreCase).Take(40).ToList();
            if (children.Count > 0)
                yield return Menus.Group("하위 폴더", children.Select(p => (object)Menus.Item(Path.GetFileName(p), () => Shell.Open(p))));
            yield return Menus.Line();
            foreach (var item in Removal(e)) yield return item;
            yield return Menus.Line();
        }
        yield return Menus.Item("폴더 추가…", ChooseFolders);
        yield return Menus.Group("보관함 위치", Places());
        yield return Menus.Item("바탕 화면 원본 아이콘 숨기기", () => Change(() => S.HideOriginals = !S.HideOriginals), S.HideOriginals);
        yield return Menus.Item("보관함 끄기", () => Change(() => S.Shelf = false));
        yield return Menus.Line();
        yield return Menus.Item("DeskKitty 메뉴…", OpenMenu);
    }

    private IEnumerable<object> Places() => new[]
    {
        ("오른쪽 아래 가로", ShelfPlace.BottomRight), ("작업 표시줄 위 중앙", ShelfPlace.BottomCenter), ("시계 아래 가로", ShelfPlace.BelowClock),
        ("오른쪽 위 세로", ShelfPlace.RightColumn), ("왼쪽 세로 · 아이콘 자리 비우기", ShelfPlace.LeftColumn),
    }.Select(p => (object)Menus.Item(p.Item1, () => Change(() =>
    {
        editor.ResetPlacement(Piece.Shelf);
        S.ShelfPlace = p.Item2;
    }), S.ShelfPlace == p.Item2));

    private IEnumerable<object> FolderItems()
    {
        yield return Menus.Item("폴더 추가…", ChooseFolders);
        if (S.Folders.Count > 0)
            yield return Menus.Group("보관함 폴더 관리", S.Folders.Select(pin =>
            {
                var path = FolderAccess.Shared.Locate(pin);
                var name = Path.GetFileName(path ?? pin.Path);
                if (path is null) return (object)Menus.Group(name + " (찾을 수 없음)", Menus.Item("보관함에서만 빼기", () => Unpin(pin)));
                return Menus.Group(name, [Menus.Item("파일 탐색기에서 열기", () => Shell.Open(path)), .. Removal(new(pin, path))]);
            }));
        yield return Menus.Group("보관함 위치", Places());
        yield return Menus.Line();
        yield return Menus.Item("바탕 화면 원본 아이콘 숨기기", () => Change(() => S.HideOriginals = !S.HideOriginals), S.HideOriginals);
        yield return Menus.Item("원본 폴더 아이콘 복구", () =>
        {
            Change(() => S.HideOriginals = false);
            if (journal.Failed || journal.Saved.Count > 0)
                Sheet.Notice("일부 폴더를 복구하지 못했습니다", "바탕 화면의 폴더 위치와 권한을 확인한 뒤 다시 시도하세요. 확인되지 않은 폴더는 변경하지 않았습니다.");
        });
    }

    private void Trash(ShelfEntry e)
    {
        var index = Shelf.Entries.ToList().FindIndex(x => x.Pin.Id == e.Pin.Id);
        var parent = Path.GetDirectoryName(e.Path) ?? "";
        var place = parent.Equals(Shell.Desktop, StringComparison.OrdinalIgnoreCase) ? "바탕 화면" : parent;
        var error = TrashIfConfirmed(e,
            () => Sheet.Confirm($"‘{e.Name}’을 휴지통으로 옮길까요?", $"폴더와 안에 있는 파일이 함께 이동합니다.\n위치: {place}", "휴지통으로 이동",
                index >= 0 ? windows[Piece.Shelf].Frame : null),
            path => Shell.Recycle(path, windows[Piece.Shelf].Handle));
        if (error is not null) Sheet.Notice("폴더를 휴지통으로 옮길 수 없습니다", error);
    }

    /// <summary>
    /// The target may be replaced while the confirmation is open. Check its identity before and
    /// after asking, and never act on another folder at the same path.
    /// </summary>
    public string? TrashIfConfirmed(ShelfEntry e, Func<bool> confirm, Func<string, bool> move)
    {
        const string changed = "폴더 이름이나 위치가 바뀌었습니다. 파일 탐색기에서 폴더를 확인해 주세요.";
        var path = Path.GetFullPath(e.Path);
        bool Same() => e.Pin.Identity is not null && FolderAccess.Shared.Identity(path) == e.Pin.Identity;
        bool Holds(string special) => (special + "\\").StartsWith(path.TrimEnd('\\') + "\\", StringComparison.OrdinalIgnoreCase);
        if (!Same()) return changed;
        if (Path.GetPathRoot(path) == path || Holds(Shell.Home) || Holds(Shell.Desktop) || Holds(Shell.Downloads)
            || Holds(Environment.GetFolderPath(Environment.SpecialFolder.Windows)) || Holds(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles))
            || Holds(Store.Folder))
            return "Windows나 사용자 계정에 필요한 폴더라서 옮기지 않았습니다.";
        if (!confirm()) return null;
        if (!Same() || S.Folders.All(f => f.Id != e.Pin.Id)) return changed;
        var hidden = journal.Saved.ContainsKey(e.Pin.Identity!);
        if (hidden)
        {
            journal.Restore(path);
            if (journal.Saved.ContainsKey(e.Pin.Identity!)) return "원래 아이콘을 복원할 수 없어 이동을 중단했습니다.";
        }
        if (!move(path))
        {
            Apply(); // Hide the original again if that setting is on.
            return "폴더 안의 파일을 사용 중인지, 이동 권한이 있는지 확인해 주세요.";
        }
        Unpin(e.Pin);
        return null;
    }
}
