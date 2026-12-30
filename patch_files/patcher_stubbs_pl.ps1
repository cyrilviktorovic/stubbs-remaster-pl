param(
    [Parameter(Mandatory=$true)][ValidateSet("detect_remaster","detect_uninstall","detect_donor","validate_donor","pick_folder","install_full","install_text","uninstall")][string]$Mode,
    [Parameter(Mandatory=$false)][string]$GameDir = "",
    [Parameter(Mandatory=$false)][string]$DonorDir = "",
    [Parameter(Mandatory=$true)][string]$PatchDir,
    [Parameter(Mandatory=$false)][string]$PromptText = "Wybierz folder"
)

$ErrorActionPreference = "Stop"

$RequiredMaps = @(
    "a10_plaza.map","a30_greenhouse.map","a40_police_station.map","a45_dance.map",
    "a50_maul.map","a60_maulfight.map","b10_farm_house.map","b30_dam.map",
    "c10_offender.map","c30_lab.map","c40_cityhall.map","c50_end.map","ui.map"
)

function Resolve-DonorRoot([string]$rawDir) {
    if (-not $rawDir) { return $null }
    $d = $rawDir.Trim().Trim('"').TrimEnd('\')
    if (-not $d -or -not (Test-Path -LiteralPath $d -PathType Container)) { return $null }

    if ((Test-Path -LiteralPath (Join-Path $d 'maps\ui.map')) -and -not (Test-Path -LiteralPath (Join-Path $d 'maps64\ui.map'))) {
        return $d
    }
    if (((Split-Path $d -Leaf) -ieq 'maps') -and (Test-Path -LiteralPath (Join-Path $d 'ui.map'))) {
        $p = Split-Path $d -Parent
        if ($p -and -not (Test-Path -LiteralPath (Join-Path $p 'maps64\ui.map'))) { return $p }
    }
    foreach ($sub in (Get-ChildItem -LiteralPath $d -Directory -ErrorAction SilentlyContinue)) {
        if ((Test-Path -LiteralPath (Join-Path $sub.FullName 'maps\ui.map')) -and -not (Test-Path -LiteralPath (Join-Path $sub.FullName 'maps64\ui.map'))) {
            return $sub.FullName
        }
    }
    return $null
}

function Test-Polish2005Donor([string]$root) {
    if (-not $root) { return $false }
    $mapsDir = Join-Path $root 'maps'
    foreach ($m in $RequiredMaps) {
        if (-not (Test-Path -LiteralPath (Join-Path $mapsDir $m) -PathType Leaf)) { return $false }
    }
    $uiPath = Join-Path $mapsDir 'ui.map'
    try {
        $fs = [System.IO.File]::Open($uiPath, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::Read)
        try {
            $hdr = New-Object byte[] 24
            if ($fs.Read($hdr, 0, 24) -ne 24) { return $false }
            if ($hdr[0] -ne 0x64 -or $hdr[1] -ne 0x61 -or $hdr[2] -ne 0x65 -or $hdr[3] -ne 0x68) { return $false }
            $ver = [System.BitConverter]::ToUInt32($hdr, 4)
            if ($ver -ne 5) { return $false }
            $idxOff = [System.BitConverter]::ToUInt32($hdr, 16)
            $metaSz = [System.BitConverter]::ToUInt32($hdr, 20)
            if ($metaSz -lt 64 -or $metaSz -gt 67108864) { return $false }
            $fs.Seek([long]$idxOff, [System.IO.SeekOrigin]::Begin) | Out-Null
            $meta = New-Object byte[] $metaSz
            $rd = 0
            while ($rd -lt $metaSz) {
                $n = $fs.Read($meta, $rd, $metaSz - $rd)
                if ($n -le 0) { return $false }
                $rd += $n
            }
            # Verify 32-bit header layout (tag index ptr at +0 == 0x40440028 or >= 0x40440000 and < 0x44000000, tag count at +12)
            $bp32 = [System.BitConverter]::ToUInt32($meta, 0)
            $tc32 = [System.BitConverter]::ToUInt32($meta, 12)
            if ($bp32 -lt 0x40440000 -or $bp32 -ge (0x40440000 + $metaSz) -or $tc32 -lt 50 -or $tc32 -gt 100000) { return $false }
            # Verify authentic Polish string "NOWA KAMPANIA" (UTF-16LE) inside ui.map metadata
            $marker = [System.Text.Encoding]::Unicode.GetBytes("NOWA KAMPANIA")
            $limit = $meta.Length - $marker.Length
            $first = $marker[0]
            for ($i = 0; $i -le $limit; $i++) {
                if ($meta[$i] -ne $first) { continue }
                $ok = $true
                for ($j = 1; $j -lt $marker.Length; $j++) {
                    if ($meta[$i + $j] -ne $marker[$j]) { $ok = $false; break }
                }
                if ($ok) { return $true }
            }
            return $false
        } finally {
            $fs.Dispose()
        }
    } catch {
        return $false
    }
}

if ($Mode -eq "detect_remaster" -or $Mode -eq "detect_uninstall") {
    $paths = [System.Collections.Generic.List[string]]::new()
    $instRoot = (Split-Path $PatchDir -Parent).TrimEnd('\')
    if ($instRoot) { $paths.Add($instRoot) }

    $gog = Get-ItemProperty 'HKLM:\SOFTWARE\WOW6432Node\GOG.com\Games\1862877679','HKLM:\SOFTWARE\GOG.com\Games\1862877679' -ErrorAction SilentlyContinue |
        Select-Object -First 1 -ExpandProperty path
    if ($gog) { $paths.Add([string]$gog) }

    $un = Get-ItemProperty @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*','HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*','HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*') -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -like 'Stubbs the Zombie*' -and $_.InstallLocation } |
        Select-Object -ExpandProperty InstallLocation
    foreach ($u in @($un)) { if ($u) { $paths.Add([string]$u) } }

    $st = (Get-ItemProperty 'HKCU:\Software\Valve\Steam' -ErrorAction SilentlyContinue).SteamPath
    if ($st) {
        $paths.Add((Join-Path $st 'steamapps\common\Stubbs the Zombie'))
        $paths.Add((Join-Path $st 'steamapps\common\Stubbs the Zombie in Rebel Without a Pulse'))
        $vdf = Join-Path $st 'steamapps\libraryfolders.vdf'
        if (Test-Path -LiteralPath $vdf -PathType Leaf) {
            foreach ($m in [regex]::Matches((Get-Content -LiteralPath $vdf -Raw), '"path"\s+"([^"]+)"')) {
                $lib = $m.Groups[1].Value -replace '\\\\', '\'
                $paths.Add((Join-Path $lib 'steamapps\common\Stubbs the Zombie'))
                $paths.Add((Join-Path $lib 'steamapps\common\Stubbs the Zombie in Rebel Without a Pulse'))
            }
        }
    }

    # Epic Games Store: Manifests (*.item), LauncherInstalled.dat, and default library folders
    $epicManDirs = [System.Collections.Generic.List[string]]::new()
    $eosMan = (Get-ItemProperty 'HKCU:\Software\Epic Games\EOS' -ErrorAction SilentlyContinue).ModSdkMetadataDir
    if ($eosMan) { $epicManDirs.Add([string]$eosMan) }
    $epicApp = Get-ItemProperty 'HKLM:\SOFTWARE\WOW6432Node\Epic Games\EpicGamesLauncher','HKLM:\SOFTWARE\Epic Games\EpicGamesLauncher' -ErrorAction SilentlyContinue |
        Select-Object -First 1 -ExpandProperty AppDataPath
    if ($epicApp) { $epicManDirs.Add((Join-Path $epicApp 'Manifests')) }
    if ($env:ProgramData) { $epicManDirs.Add((Join-Path $env:ProgramData 'Epic\EpicGamesLauncher\Data\Manifests')) }

    $seenManDirs = @{}
    foreach ($md in $epicManDirs) {
        if (-not $md) { continue }
        $mdNorm = $md.Trim().Trim('"').TrimEnd('\').ToLowerInvariant()
        if ($seenManDirs.ContainsKey($mdNorm)) { continue }
        $seenManDirs[$mdNorm] = $true
        if (Test-Path -LiteralPath $md -PathType Container) {
            foreach ($it in (Get-ChildItem -LiteralPath $md -Filter '*.item' -File -ErrorAction SilentlyContinue)) {
                try {
                    $j = Get-Content -LiteralPath $it.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
                    if ($j -and $j.InstallLocation) { $paths.Add([string]$j.InstallLocation) }
                } catch {}
            }
        }
    }

    if ($env:ProgramData) {
        $epicDat = Join-Path $env:ProgramData 'Epic\UnrealEngineLauncher\LauncherInstalled.dat'
        if (Test-Path -LiteralPath $epicDat -PathType Leaf) {
            try {
                $dat = Get-Content -LiteralPath $epicDat -Raw -Encoding UTF8 | ConvertFrom-Json
                if ($dat -and $dat.InstallationList) {
                    foreach ($e in $dat.InstallationList) {
                        if ($e -and $e.InstallLocation) { $paths.Add([string]$e.InstallLocation) }
                    }
                }
            } catch {}
        }
    }

    foreach ($drv in (Get-PSDrive -PSProvider FileSystem -ErrorAction SilentlyContinue)) {
        try {
            if ($drv.Root -and $drv.Root.Length -le 4) {
                $paths.Add((Join-Path $drv.Root 'Program Files\Epic Games\StubbsTheZombie'))
                $paths.Add((Join-Path $drv.Root 'Program Files\Epic Games\Stubbs the Zombie in Rebel Without a Pulse'))
                $paths.Add((Join-Path $drv.Root 'Epic Games\StubbsTheZombie'))
                $paths.Add((Join-Path $drv.Root 'Epic Games\Stubbs the Zombie in Rebel Without a Pulse'))
            }
        } catch {}
    }

    if ($instRoot) {
        $parentDir = Split-Path $instRoot -Parent
        if ($parentDir) {
            $paths.Add((Join-Path $parentDir 'Stubbs the Zombie in Rebel Without a Pulse'))
            $paths.Add((Join-Path $parentDir 'Stubbs the Zombie'))
            $paths.Add((Join-Path $parentDir 'StubbsTheZombie'))
        }
    }

    foreach ($p in $paths) {
        if (-not $p) { continue }
        $p = $p.Trim().Trim('"').TrimEnd('\')
        if (-not $p) { continue }
        if ($Mode -eq "detect_remaster") {
            if ((Test-Path -LiteralPath (Join-Path $p 'StubbsTheZombie.exe') -PathType Leaf) -and (Test-Path -LiteralPath (Join-Path $p 'maps64\ui.map') -PathType Leaf)) {
                Write-Output $p
                exit 0
            }
        } else {
            if (Test-Path -LiteralPath (Join-Path $p 'backup_before_pl\maps64_backup.json') -PathType Leaf) {
                Write-Output $p
                exit 0
            }
        }
    }
    exit 0
}

if ($Mode -eq "detect_donor") {
    $cands = [System.Collections.Generic.List[string]]::new()
    $instRoot = (Split-Path $PatchDir -Parent).TrimEnd('\')
    if ($instRoot) {
        $cands.Add($instRoot)
        $parentDir = Split-Path $instRoot -Parent
        if ($parentDir) {
            $cands.Add((Join-Path $parentDir 'Stubbs the Zombie PL'))
            $cands.Add((Join-Path $parentDir 'Stubbs the Zombie 2005'))
            $cands.Add((Join-Path $parentDir 'Stubbs the Zombie'))
            foreach ($sub in (Get-ChildItem -LiteralPath $parentDir -Directory -ErrorAction SilentlyContinue)) {
                if ($sub.Name -like '*Stubbs*') { $cands.Add($sub.FullName) }
            }
        }
    }

    $un = Get-ItemProperty @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*','HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*','HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*') -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -like '*Stubbs*' -and $_.InstallLocation } |
        Select-Object -ExpandProperty InstallLocation
    foreach ($u in @($un)) { if ($u) { $cands.Add([string]$u) } }

    foreach ($regPath in @('HKLM:\SOFTWARE\WOW6432Node\CD Projekt\*','HKLM:\SOFTWARE\CD Projekt\*','HKLM:\SOFTWARE\WOW6432Node\Aspyr\*','HKLM:\SOFTWARE\Aspyr\*')) {
        $props = Get-ItemProperty $regPath -ErrorAction SilentlyContinue
        foreach ($pr in $props) {
            foreach ($propName in @('Path','InstallPath','InstallDir','InstallLocation','Folder')) {
                if ($pr.PSObject.Properties[$propName] -and $pr.$propName) { $cands.Add([string]$pr.$propName) }
            }
        }
    }

    foreach ($drv in (Get-PSDrive -PSProvider FileSystem -ErrorAction SilentlyContinue)) {
        try {
            if ($drv.Root -and $drv.Root.Length -le 4) {
                $cands.Add((Join-Path $drv.Root 'Program Files (x86)\CD Projekt\Stubbs the Zombie'))
                $cands.Add((Join-Path $drv.Root 'Program Files (x86)\Aspyr\Stubbs the Zombie'))
                $cands.Add((Join-Path $drv.Root 'Program Files\Aspyr\Stubbs the Zombie'))
                $cands.Add((Join-Path $drv.Root 'Games\Stubbs the Zombie PL'))
                $cands.Add((Join-Path $drv.Root 'Games\Stubbs the Zombie'))
            }
        } catch {}
    }

    $seen = @{}
    foreach ($c in $cands) {
        $resolved = Resolve-DonorRoot $c
        if (-not $resolved) { continue }
        $key = $resolved.ToLowerInvariant()
        if ($seen.ContainsKey($key)) { continue }
        $seen[$key] = $true
        if (Test-Polish2005Donor $resolved) {
            Write-Output $resolved
            exit 0
        }
    }
    exit 0
}

if ($Mode -eq "validate_donor") {
    $resolved = Resolve-DonorRoot $DonorDir
    if (-not $resolved) {
        [Console]::Error.WriteLine("[ERROR] Nie znaleziono pliku maps\\ui.map (wydanie 2005) w: $DonorDir")
        exit 2
    }
    if (-not (Test-Polish2005Donor $resolved)) {
        [Console]::Error.WriteLine("[ERROR] Wskazany folder nie jest kompletna polska wersja Stubbs the Zombie z 2005 roku: $resolved")
        exit 2
    }
    Write-Output $resolved
    exit 0
}

if ($Mode -eq "pick_folder") {
    Add-Type -AssemblyName System.Windows.Forms
    $f = New-Object System.Windows.Forms.Form
    $f.TopMost = $true
    $d = New-Object System.Windows.Forms.FolderBrowserDialog
    $d.Description = $PromptText
    $d.ShowNewFolderButton = $false
    if ($d.ShowDialog($f) -eq [System.Windows.Forms.DialogResult]::OK) {
        Write-Output $d.SelectedPath
    }
    $f.Dispose()
    exit 0
}

if ($Mode -eq "install_full" -or $Mode -eq "install_text") {
    $resolvedDonor = Resolve-DonorRoot $DonorDir
    if (-not $resolvedDonor -or -not (Test-Polish2005Donor $resolvedDonor)) {
        throw "Invalid or non-Polish 2005 donor directory: $DonorDir"
    }
    $DonorDir = $resolvedDonor
}

$csCode = @"
using System;
using System.IO;
using System.IO.Compression;
using System.Text;
using System.Collections;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Web.Script.Serialization;

public static class StubbsPlDonorPatcher
{
    private const ulong BLAM_BASE = 0x40440000UL;
    private const uint DAEH_MAGIC = 0x68656164U;
    private const int DXT1_FMT = 14;
    private const int DXT3_FMT = 15;
    private const int MAP_ALIGN = 512;
    private const long MAX_MAP_SIZE = 0x3FFFFFFFL;
    private static readonly byte[] ZeroPad512 = new byte[MAP_ALIGN];

    private static bool IsValidMetaRange(ulong ptr, ulong len, int metaLen)
    {
        return ptr >= BLAM_BASE && len <= (ulong)metaLen && (ptr - BLAM_BASE) <= (ulong)metaLen - len;
    }

    private static bool BytesEqualRange(byte[] a, byte[] b, int len)
    {
        for (int i = 0; i < len; i++) if (a[i] != b[i]) return false;
        return true;
    }

    private static byte[] EnsureBuffer(byte[] buf, int needed)
    {
        if (buf != null && buf.Length >= needed) return buf;
        int cap = Math.Max(needed, 65536);
        return new byte[cap];
    }

    private static uint ReadU32(byte[] b, int off) { return BitConverter.ToUInt32(b, off); }
    private static ushort ReadU16(byte[] b, int off) { return BitConverter.ToUInt16(b, off); }
    private static ulong ReadU64(byte[] b, int off) { return BitConverter.ToUInt64(b, off); }

    private static string ReadAscii4(byte[] b, int off)
    {
        return new string(new char[] { (char)b[off], (char)b[off + 1], (char)b[off + 2], (char)b[off + 3] });
    }

    private static string ReadCStringLatin1(byte[] b, int off)
    {
        int end = off;
        while (end < b.Length && b[end] != 0) end++;
        char[] ch = new char[end - off];
        for (int i = 0; i < ch.Length; i++) ch[i] = (char)b[off + i];
        return new string(ch);
    }

    private static byte[] ParseHex(string hex)
    {
        if (string.IsNullOrEmpty(hex)) return new byte[0];
        int n = hex.Length / 2;
        byte[] b = new byte[n];
        for (int i = 0; i < n; i++) b[i] = Convert.ToByte(hex.Substring(i * 2, 2), 16);
        return b;
    }

    private static bool MatchAt(byte[] buf, int off, byte[] pat)
    {
        if (off < 0 || off + pat.Length > buf.Length) return false;
        for (int i = 0; i < pat.Length; i++) if (buf[off + i] != pat[i]) return false;
        return true;
    }

    private static int FindUnique(byte[] buf, byte[] pat)
    {
        if (pat.Length < 8) return -1;
        int found = -1;
        int limit = buf.Length - pat.Length;
        byte first = pat[0];
        for (int i = 0; i <= limit; i++)
        {
            if (buf[i] != first) continue;
            bool ok = true;
            for (int j = 1; j < pat.Length; j++) { if (buf[i + j] != pat[j]) { ok = false; break; } }
            if (ok) { if (found != -1) return -2; found = i; }
        }
        return found;
    }

    private static void ReadExact(Stream s, byte[] buf, int off, int len)
    {
        int rd = 0;
        while (rd < len)
        {
            int n = s.Read(buf, off + rd, len - rd);
            if (n <= 0) throw new Exception("Unexpected EOF reading stream.");
            rd += n;
        }
    }

    private static void WriteUInt32LE(Stream s, long off, uint val)
    {
        s.Seek(off, SeekOrigin.Begin);
        byte[] b = BitConverter.GetBytes(val);
        s.Write(b, 0, 4);
    }

    private static void WriteU32Buf(Stream s, uint val)
    {
        byte[] b = BitConverter.GetBytes(val);
        s.Write(b, 0, 4);
    }

    // ----------------- Blam Map Metadata Loader -----------------
    private class MapMeta
    {
        public uint FileSize;
        public uint IdxOff;
        public uint MetaSz;
        public byte[] Meta;
    }

    private static MapMeta LoadMapMeta(string mapPath)
    {
        using (var fs = new FileStream(mapPath, FileMode.Open, FileAccess.Read, FileShare.Read))
        {
            byte[] hdr = new byte[24];
            ReadExact(fs, hdr, 0, 24);
            if (ReadU32(hdr, 0) != DAEH_MAGIC)
                throw new Exception("Invalid daeh map header: " + mapPath);
            uint ver = ReadU32(hdr, 4);
            if (ver != 5) throw new Exception("Unsupported map version " + ver + ": " + mapPath);
            uint fsz = ReadU32(hdr, 8);
            uint idxOff = ReadU32(hdr, 16);
            uint metaSz = ReadU32(hdr, 20);
            byte[] meta = new byte[metaSz];
            fs.Seek(idxOff, SeekOrigin.Begin);
            ReadExact(fs, meta, 0, (int)metaSz);
            return new MapMeta { FileSize = fsz, IdxOff = idxOff, MetaSz = metaSz, Meta = meta };
        }
    }

    // ----------------- 32-bit Donor Text Extraction (CP1250) -----------------
    private static readonly Encoding CP1250 = Encoding.GetEncoding(1250);

    private static string DecodePlU16(byte[] raw, int off, int len)
    {
        string u16 = Encoding.Unicode.GetString(raw, off, len).TrimEnd('\0');
        bool allByte = true;
        for (int i = 0; i < u16.Length; i++) if (u16[i] > 255) { allByte = false; break; }
        if (allByte && u16.Length > 0)
        {
            byte[] bs = new byte[u16.Length];
            for (int i = 0; i < u16.Length; i++) bs[i] = (byte)u16[i];
            return CP1250.GetString(bs);
        }
        return u16;
    }

    private static List<string> ExtractUstr32(byte[] meta, int drel)
    {
        var res = new List<string>();
        uint cnt = ReadU32(meta, drel);
        uint ptr = ReadU32(meta, drel + 4);
        if (cnt == 0 || ptr < BLAM_BASE || ptr >= BLAM_BASE + (ulong)meta.Length) return res;
        int baseOff = (int)(ptr - BLAM_BASE);
        for (uint i = 0; i < cnt; i++)
        {
            int eOff = baseOff + (int)i * 20;
            uint sz = ReadU32(meta, eOff);
            uint sptr = ReadU32(meta, eOff + 12);
            if (sz > 0 && sptr >= BLAM_BASE && sptr + sz <= BLAM_BASE + (ulong)meta.Length)
                res.Add(DecodePlU16(meta, (int)(sptr - BLAM_BASE), (int)sz));
            else
                res.Add("");
        }
        return res;
    }

    private static List<string> ExtractStrList32(byte[] meta, int drel)
    {
        var res = new List<string>();
        uint cnt = ReadU32(meta, drel);
        uint ptr = ReadU32(meta, drel + 4);
        if (cnt == 0 || ptr < BLAM_BASE || ptr >= BLAM_BASE + (ulong)meta.Length) return res;
        int baseOff = (int)(ptr - BLAM_BASE);
        for (uint i = 0; i < cnt; i++)
        {
            int eOff = baseOff + (int)i * 20;
            uint sz = ReadU32(meta, eOff);
            uint sptr = ReadU32(meta, eOff + 12);
            if (sz > 0 && sptr >= BLAM_BASE && sptr + sz <= BLAM_BASE + (ulong)meta.Length)
            {
                int sOff = (int)(sptr - BLAM_BASE);
                int sLen = (int)sz;
                while (sLen > 0 && meta[sOff + sLen - 1] == 0) sLen--;
                res.Add(CP1250.GetString(meta, sOff, sLen));
            }
            else
                res.Add("");
        }
        return res;
    }

    private static List<string> ExtractHmt32(byte[] meta, int drel)
    {
        var res = new List<string>();
        uint sz = ReadU32(meta, drel);
        uint sptr = ReadU32(meta, drel + 12);
        if (sz == 0 || sptr < BLAM_BASE || sptr + sz > BLAM_BASE + (ulong)meta.Length) return res;
        string rawU16 = Encoding.Unicode.GetString(meta, (int)(sptr - BLAM_BASE), (int)sz);
        string[] parts = rawU16.Split('\0');
        foreach (string seg in parts)
        {
            bool allByte = true;
            for (int i = 0; i < seg.Length; i++) if (seg[i] > 255) { allByte = false; break; }
            if (allByte && seg.Length > 0)
            {
                byte[] bs = new byte[seg.Length];
                for (int i = 0; i < seg.Length; i++) bs[i] = (byte)seg[i];
                res.Add(CP1250.GetString(bs));
            }
            else
                res.Add(seg);
        }
        return res;
    }

    private static Dictionary<string, int> IndexDonorTextTags32(byte[] meta)
    {
        var dict = new Dictionary<string, int>(StringComparer.Ordinal);
        uint bp = ReadU32(meta, 0);
        uint tc = ReadU32(meta, 12);
        int arrRel = (int)(bp - BLAM_BASE);
        for (uint i = 0; i < tc; i++)
        {
            int tOff = arrRel + (int)i * 32;
            string c1 = ReadAscii4(meta, tOff);
            string cls = null;
            if (c1 == "rtsu") cls = "ustr";
            else if (c1 == "#rts") cls = "str#";
            else if (c1 == " tmh") cls = "hmt ";
            if (cls == null) continue;
            uint np = ReadU32(meta, tOff + 16);
            uint dp = ReadU32(meta, tOff + 20);
            string nm = ReadCStringLatin1(meta, (int)(np - BLAM_BASE));
            string key = cls + "|" + nm;
            if (!dict.ContainsKey(key)) dict[key] = (int)(dp - BLAM_BASE);
        }
        return dict;
    }

    private static void BuildLocalizationBin(string origLocPath, string targetLocPath, Dictionary<string, MapMeta> donorMetaCache, IList stringsSpec)
    {
        byte[] origRaw = File.ReadAllBytes(origLocPath);
        uint numCols = ReadU32(origRaw, 0);
        if (numCols != 7) throw new Exception("Expected 7 original language tables in localization.bin, got " + numCols);

        // Parse Table 0 and Table 1 ("english") to get English unique_chars
        int p = 4;
        string enUc = "";
        for (uint ti = 0; ti < numCols; ti++)
        {
            p += 4; // col_id
            int nlen = (int)ReadU32(origRaw, p); p += 4;
            p += nlen; // table name
            p += 4; // region_unk
            int scnt = (int)ReadU32(origRaw, p); p += 4;
            p += 4 * scnt; // offs
            int poolSz = (int)ReadU32(origRaw, p); p += 4;
            p += poolSz;
            int ucSz = (int)ReadU32(origRaw, p); p += 4;
            if (ti == 1) enUc = Encoding.UTF8.GetString(origRaw, p, ucSz - 1);
            p += ucSz;
        }
        if (p != origRaw.Length) throw new Exception("localization.bin parse length mismatch.");

        // Index Donor map text tags on demand using pre-loaded donor metadata cache
        var donorTagIndexes = new Dictionary<string, Dictionary<string, int>>(StringComparer.OrdinalIgnoreCase);
        var donorExtracted = new Dictionary<string, List<string>>(StringComparer.Ordinal);

        var plStrs = new List<string>(stringsSpec.Count);
        foreach (IList item in stringsSpec)
        {
            string kind = (string)item[0];
            if (kind == "t")
            {
                plStrs.Add((string)item[1]);
            }
            else if (kind == "d")
            {
                string mapName = (string)item[1];
                string cls = (string)item[2];
                string tagName = (string)item[3];
                int idx = Convert.ToInt32(item[4]);
                string cacheKey = mapName + "|" + cls + "|" + tagName;
                List<string> lst;
                if (!donorExtracted.TryGetValue(cacheKey, out lst))
                {
                    MapMeta mm;
                    if (!donorMetaCache.TryGetValue(mapName, out mm))
                        throw new Exception("Donor map metadata not loaded: " + mapName);
                    byte[] meta = mm.Meta;
                    Dictionary<string, int> tIdx;
                    if (!donorTagIndexes.TryGetValue(mapName, out tIdx))
                    {
                        tIdx = IndexDonorTextTags32(meta);
                        donorTagIndexes[mapName] = tIdx;
                    }
                    int drel;
                    if (!tIdx.TryGetValue(cls + "|" + tagName, out drel))
                        throw new Exception("Donor text tag missing: " + cacheKey);
                    if (cls == "ustr") lst = ExtractUstr32(meta, drel);
                    else if (cls == "str#") lst = ExtractStrList32(meta, drel);
                    else lst = ExtractHmt32(meta, drel);
                    donorExtracted[cacheKey] = lst;
                }
                if (idx < 0 || idx >= lst.Count)
                    throw new Exception("Donor string index out of bounds: " + cacheKey + "[" + idx + "]");
                plStrs.Add(lst[idx]);
            }
            else
            {
                throw new Exception("Unknown string spec kind: " + kind);
            }
        }

        // Build UTF-8 pool & offsets
        var poolMs = new MemoryStream();
        uint[] offs = new uint[plStrs.Count];
        for (int i = 0; i < plStrs.Count; i++)
        {
            offs[i] = (uint)poolMs.Position;
            byte[] utf8 = Encoding.UTF8.GetBytes(plStrs[i]);
            poolMs.Write(utf8, 0, utf8.Length);
            poolMs.WriteByte(0);
        }
        byte[] poolBytes = poolMs.ToArray();

        // Build unique_chars in canonical order
        var seenCh = new HashSet<char>();
        var ucSb = new StringBuilder();
        string extraPolish = "\u0105\u0107\u0119\u0142\u0144\u00f3\u015b\u017a\u017c\u0104\u0106\u0118\u0141\u0143\u00d3\u015a\u0179\u017b\u201e\u201d\u2013\u2014\u2026\u00ab\u00bb";
        foreach (char ch in enUc) if (ch != '\0' && seenCh.Add(ch)) ucSb.Append(ch);
        foreach (char ch in extraPolish) if (ch != '\0' && seenCh.Add(ch)) ucSb.Append(ch);
        foreach (string s in plStrs) foreach (char ch in s) if (ch != '\0' && seenCh.Add(ch)) ucSb.Append(ch);
        byte[] ucBytes = Encoding.UTF8.GetBytes(ucSb.ToString());

        // Serialize Table 7 ("polish")
        var tblMs = new MemoryStream();
        byte[] nameBytes = Encoding.ASCII.GetBytes("polish");
        WriteU32Buf(tblMs, 7u);
        WriteU32Buf(tblMs, (uint)nameBytes.Length);
        tblMs.Write(nameBytes, 0, nameBytes.Length);
        WriteU32Buf(tblMs, 0u); // region_unk
        WriteU32Buf(tblMs, (uint)plStrs.Count);
        for (int i = 0; i < offs.Length; i++) WriteU32Buf(tblMs, offs[i]);
        WriteU32Buf(tblMs, (uint)poolBytes.Length);
        tblMs.Write(poolBytes, 0, poolBytes.Length);
        WriteU32Buf(tblMs, (uint)(ucBytes.Length + 1));
        tblMs.Write(ucBytes, 0, ucBytes.Length);
        tblMs.WriteByte(0);
        byte[] tbl7 = tblMs.ToArray();

        string tmp = targetLocPath + ".plpatch.tmp";
        using (var fs = new FileStream(tmp, FileMode.Create, FileAccess.Write, FileShare.None))
        {
            WriteU32Buf(fs, 8u);
            fs.Write(origRaw, 4, origRaw.Length - 4);
            fs.Write(tbl7, 0, tbl7.Length);
        }
        File.Copy(tmp, targetLocPath, true);
        File.Delete(tmp);
    }

    // ----------------- Pure C# DXT1/DXT3 Decoder + Catmull-Rom 2x Upscaler + DXT1/DXT3 Encoder -----------------
    private static ushort To565(int r, int g, int b)
    {
        int r5 = (r * 31 + 127) / 255;
        int g6 = (g * 63 + 127) / 255;
        int b5 = (b * 31 + 127) / 255;
        return (ushort)((r5 << 11) | (g6 << 5) | b5);
    }

    private static void From565(ushort c, out int r, out int g, out int b)
    {
        int r5 = (c >> 11) & 31;
        int g6 = (c >> 5) & 63;
        int b5 = c & 31;
        r = (r5 << 3) | (r5 >> 2);
        g = (g6 << 2) | (g6 >> 4);
        b = (b5 << 3) | (b5 >> 2);
    }

    private static byte[] DecodeDxtToRgba(byte[] raw, int w, int h, int fmt)
    {
        byte[] rgba = new byte[w * h * 4];
        int bw = Math.Max(1, (w + 3) / 4);
        int bh = Math.Max(1, (h + 3) / 4);
        int bsz = (fmt == DXT1_FMT) ? 8 : 16;
        int pos = 0;
        int[] pr = new int[4]; int[] pg = new int[4]; int[] pb = new int[4]; int[] pa = new int[4];

        for (int by = 0; by < bh; by++)
        {
            for (int bx = 0; bx < bw; bx++)
            {
                int cOff = (fmt == DXT3_FMT) ? (pos + 8) : pos;
                ushort c0 = (ushort)(raw[cOff] | (raw[cOff + 1] << 8));
                ushort c1 = (ushort)(raw[cOff + 2] | (raw[cOff + 3] << 8));
                From565(c0, out pr[0], out pg[0], out pb[0]);
                From565(c1, out pr[1], out pg[1], out pb[1]);
                pa[0] = 255; pa[1] = 255; pa[2] = 255; pa[3] = 255;

                if (fmt == DXT3_FMT || c0 > c1)
                {
                    pr[2] = (2 * pr[0] + pr[1] + 1) / 3;
                    pg[2] = (2 * pg[0] + pg[1] + 1) / 3;
                    pb[2] = (2 * pb[0] + pb[1] + 1) / 3;
                    pr[3] = (pr[0] + 2 * pr[1] + 1) / 3;
                    pg[3] = (pg[0] + 2 * pg[1] + 1) / 3;
                    pb[3] = (pb[0] + 2 * pb[1] + 1) / 3;
                }
                else
                {
                    pr[2] = (pr[0] + pr[1]) >> 1;
                    pg[2] = (pg[0] + pg[1]) >> 1;
                    pb[2] = (pb[0] + pb[1]) >> 1;
                    pr[3] = 0; pg[3] = 0; pb[3] = 0; pa[3] = 0;
                }

                uint bits = (uint)(raw[cOff + 4] | (raw[cOff + 5] << 8) | (raw[cOff + 6] << 16) | (raw[cOff + 7] << 24));
                for (int py = 0; py < 4; py++)
                {
                    int dy = by * 4 + py;
                    if (dy >= h) continue;
                    int aRow = (fmt == DXT3_FMT) ? (raw[pos + py * 2] | (raw[pos + py * 2 + 1] << 8)) : 0;
                    for (int px = 0; px < 4; px++)
                    {
                        int dx = bx * 4 + px;
                        if (dx >= w) continue;
                        int idx = (int)((bits >> (2 * (py * 4 + px))) & 3u);
                        int o = (dy * w + dx) * 4;
                        rgba[o] = (byte)pr[idx];
                        rgba[o + 1] = (byte)pg[idx];
                        rgba[o + 2] = (byte)pb[idx];
                        if (fmt == DXT3_FMT)
                            rgba[o + 3] = (byte)(((aRow >> (px * 4)) & 15) * 17);
                        else
                            rgba[o + 3] = (byte)pa[idx];
                    }
                }
                pos += bsz;
            }
        }
        return rgba;
    }

    private static void CatmullRomWeights(float t, out float w0, out float w1, out float w2, out float w3)
    {
        float t2 = t * t;
        float t3 = t2 * t;
        w0 = -0.5f * t3 + t2 - 0.5f * t;
        w1 =  1.5f * t3 - 2.5f * t2 + 1.0f;
        w2 = -1.5f * t3 + 2.0f * t2 + 0.5f * t;
        w3 =  0.5f * t3 - 0.5f * t2;
    }

    private static byte ClampByte(float v)
    {
        if (v <= 0f) return 0;
        if (v >= 255f) return 255;
        return (byte)(v + 0.5f);
    }

    private static byte[] ResizeCatmullRomRgba(byte[] src, int sw, int sh, int dw, int dh)
    {
        float[] tmp = new float[dw * sh * 4];
        int[] x0 = new int[dw]; int[] x1 = new int[dw]; int[] x2 = new int[dw]; int[] x3 = new int[dw];
        float[] wx0 = new float[dw]; float[] wx1 = new float[dw]; float[] wx2 = new float[dw]; float[] wx3 = new float[dw];

        for (int x = 0; x < dw; x++)
        {
            float fx = (x + 0.5f) * sw / dw - 0.5f;
            int ix = (int)Math.Floor(fx);
            float t = fx - ix;
            CatmullRomWeights(t, out wx0[x], out wx1[x], out wx2[x], out wx3[x]);
            x0[x] = Math.Max(0, Math.Min(sw - 1, ix - 1));
            x1[x] = Math.Max(0, Math.Min(sw - 1, ix));
            x2[x] = Math.Max(0, Math.Min(sw - 1, ix + 1));
            x3[x] = Math.Max(0, Math.Min(sw - 1, ix + 2));
        }

        for (int y = 0; y < sh; y++)
        {
            int sRow = y * sw * 4;
            int tRow = y * dw * 4;
            for (int x = 0; x < dw; x++)
            {
                int i0 = sRow + x0[x] * 4;
                int i1 = sRow + x1[x] * 4;
                int i2 = sRow + x2[x] * 4;
                int i3 = sRow + x3[x] * 4;
                float a0 = wx0[x], a1 = wx1[x], a2 = wx2[x], a3 = wx3[x];
                int d = tRow + x * 4;
                tmp[d]     = src[i0]     * a0 + src[i1]     * a1 + src[i2]     * a2 + src[i3]     * a3;
                tmp[d + 1] = src[i0 + 1] * a0 + src[i1 + 1] * a1 + src[i2 + 1] * a2 + src[i3 + 1] * a3;
                tmp[d + 2] = src[i0 + 2] * a0 + src[i1 + 2] * a1 + src[i2 + 2] * a2 + src[i3 + 2] * a3;
                tmp[d + 3] = src[i0 + 3] * a0 + src[i1 + 3] * a1 + src[i2 + 3] * a2 + src[i3 + 3] * a3;
            }
        }

        byte[] dst = new byte[dw * dh * 4];
        for (int y = 0; y < dh; y++)
        {
            float fy = (y + 0.5f) * sh / dh - 0.5f;
            int iy = (int)Math.Floor(fy);
            float t = fy - iy;
            float wy0, wy1, wy2, wy3;
            CatmullRomWeights(t, out wy0, out wy1, out wy2, out wy3);
            int y0 = Math.Max(0, Math.Min(sh - 1, iy - 1)) * dw * 4;
            int y1 = Math.Max(0, Math.Min(sh - 1, iy))     * dw * 4;
            int y2 = Math.Max(0, Math.Min(sh - 1, iy + 1)) * dw * 4;
            int y3 = Math.Max(0, Math.Min(sh - 1, iy + 2)) * dw * 4;
            int dRow = y * dw * 4;
            for (int x = 0; x < dw * 4; x++)
            {
                dst[dRow + x] = ClampByte(tmp[y0 + x] * wy0 + tmp[y1 + x] * wy1 + tmp[y2 + x] * wy2 + tmp[y3 + x] * wy3);
            }
        }
        return dst;
    }

    private static void CompressColorBlock(byte[] rgba, int[] pixIdx, byte[] dst, int dstOff)
    {
        int minR = 255, minG = 255, minB = 255;
        int maxR = 0, maxG = 0, maxB = 0;
        for (int i = 0; i < 16; i++)
        {
            int p = pixIdx[i];
            int r = rgba[p], g = rgba[p + 1], b = rgba[p + 2];
            if (r < minR) minR = r; if (r > maxR) maxR = r;
            if (g < minG) minG = g; if (g > maxG) maxG = g;
            if (b < minB) minB = b; if (b > maxB) maxB = b;
        }
        int inR = (maxR - minR) >> 4;
        int inG = (maxG - minG) >> 4;
        int inB = (maxB - minB) >> 4;
        minR = Math.Min(255, minR + inR); maxR = Math.Max(0, maxR - inR);
        minG = Math.Min(255, minG + inG); maxG = Math.Max(0, maxG - inG);
        minB = Math.Min(255, minB + inB); maxB = Math.Max(0, maxB - inB);

        int cR = (minR + maxR) >> 1, cG = (minG + maxG) >> 1, cB = (minB + maxB) >> 1;
        long covRG = 0, covRB = 0;
        for (int i = 0; i < 16; i++)
        {
            int p = pixIdx[i];
            int dr = rgba[p] - cR, dg = rgba[p + 1] - cG, db = rgba[p + 2] - cB;
            covRG += (long)dr * dg;
            covRB += (long)dr * db;
        }
        int e0R = maxR, e0G = maxG, e0B = maxB;
        int e1R = minR, e1G = minG, e1B = minB;
        if (covRG < 0) { int t = e0G; e0G = e1G; e1G = t; }
        if (covRB < 0) { int t = e0B; e0B = e1B; e1B = t; }

        ushort c0 = To565(e0R, e0G, e0B);
        ushort c1 = To565(e1R, e1G, e1B);
        if (c0 < c1) { ushort t = c0; c0 = c1; c1 = t; }

        int r0, g0, b0, r1, g1, b1;
        From565(c0, out r0, out g0, out b0);
        From565(c1, out r1, out g1, out b1);

        int[] pr = new int[4]; int[] pg = new int[4]; int[] pb = new int[4];
        pr[0] = r0; pg[0] = g0; pb[0] = b0;
        pr[1] = r1; pg[1] = g1; pb[1] = b1;
        pr[2] = (2 * r0 + r1 + 1) / 3; pg[2] = (2 * g0 + g1 + 1) / 3; pb[2] = (2 * b0 + b1 + 1) / 3;
        pr[3] = (r0 + 2 * r1 + 1) / 3; pg[3] = (g0 + 2 * g1 + 1) / 3; pb[3] = (b0 + 2 * b1 + 1) / 3;

        uint bits = 0;
        if (c0 != c1)
        {
            for (int i = 0; i < 16; i++)
            {
                int p = pixIdx[i];
                int r = rgba[p], g = rgba[p + 1], b = rgba[p + 2];
                int bestK = 0, bestD = int.MaxValue;
                for (int k = 0; k < 4; k++)
                {
                    int dr = r - pr[k], dg = g - pg[k], db = b - pb[k];
                    int d = dr * dr * 3 + dg * dg * 6 + db * db;
                    if (d < bestD) { bestD = d; bestK = k; }
                }
                bits |= ((uint)bestK << (2 * i));
            }
        }
        dst[dstOff]     = (byte)(c0 & 0xFF);
        dst[dstOff + 1] = (byte)(c0 >> 8);
        dst[dstOff + 2] = (byte)(c1 & 0xFF);
        dst[dstOff + 3] = (byte)(c1 >> 8);
        dst[dstOff + 4] = (byte)(bits & 0xFF);
        dst[dstOff + 5] = (byte)((bits >> 8) & 0xFF);
        dst[dstOff + 6] = (byte)((bits >> 16) & 0xFF);
        dst[dstOff + 7] = (byte)((bits >> 24) & 0xFF);
    }

    private static byte[] EncodeSurface(byte[] rgba, int w, int h, int fmt)
    {
        int bw = Math.Max(1, (w + 3) / 4);
        int bh = Math.Max(1, (h + 3) / 4);
        int bsz = (fmt == DXT1_FMT) ? 8 : 16;
        byte[] outBuf = new byte[bw * bh * bsz];
        int[] pixIdx = new int[16];
        int pos = 0;
        for (int by = 0; by < bh; by++)
        {
            for (int bx = 0; bx < bw; bx++)
            {
                for (int py = 0; py < 4; py++)
                {
                    int sy = Math.Min(h - 1, by * 4 + py);
                    for (int px = 0; px < 4; px++)
                    {
                        int sx = Math.Min(w - 1, bx * 4 + px);
                        pixIdx[py * 4 + px] = (sy * w + sx) * 4;
                    }
                }
                if (fmt == DXT3_FMT)
                {
                    for (int row = 0; row < 4; row++)
                    {
                        int a0 = (rgba[pixIdx[row * 4 + 0] + 3] * 15 + 127) / 255;
                        int a1 = (rgba[pixIdx[row * 4 + 1] + 3] * 15 + 127) / 255;
                        int a2 = (rgba[pixIdx[row * 4 + 2] + 3] * 15 + 127) / 255;
                        int a3 = (rgba[pixIdx[row * 4 + 3] + 3] * 15 + 127) / 255;
                        outBuf[pos + row * 2 + 0] = (byte)(a0 | (a1 << 4));
                        outBuf[pos + row * 2 + 1] = (byte)(a2 | (a3 << 4));
                    }
                    CompressColorBlock(rgba, pixIdx, outBuf, pos + 8);
                }
                else
                {
                    CompressColorBlock(rgba, pixIdx, outBuf, pos);
                }
                pos += bsz;
            }
        }
        return outBuf;
    }

    // ----------------- Blam bitm & snd! Scanners -----------------
    private class BitmSub
    {
        public int W, H, Fmt, Mips;
        public uint POff, PSize;
    }

    private static readonly byte[] SotrPresetBlob = new byte[] {
        0x13, 0xB0, 0xB0, 0xFB, 0xCF, 0xC0, 0x30, 0xC1, 0x89, 0x81, 0xE1, 0x09, 0x10, 0x6B, 0x38, 0x33,
        0x30, 0xF4, 0x03, 0x71, 0x05, 0x90, 0x7D, 0x1C, 0x48, 0x1F, 0x00, 0xD2, 0x62, 0x40, 0xDA, 0xC0,
        0x81, 0x81, 0x81, 0x03, 0x48, 0xEB, 0xC2, 0xD8, 0x40, 0xF1, 0x7B, 0x40, 0xB6, 0x03, 0x90, 0x3D,
        0xC3, 0x89, 0xA1, 0xE1, 0x15, 0x98, 0xAD, 0xC0, 0x00, 0x54, 0x5D, 0x50, 0x2B, 0x22, 0x0E, 0xA4,
        0x95, 0xA6, 0x2C, 0x55, 0x12, 0x00, 0xD2, 0x26, 0x7B, 0xCE, 0x5A, 0x71, 0x01, 0x69, 0xBF, 0x5B,
        0x6F, 0x32, 0x59, 0x81, 0x74, 0xD9, 0x8B, 0x6F, 0xED, 0xA7, 0xFE, 0xFE, 0xFF, 0xAF, 0x96, 0x93,
        0x5A, 0x96, 0x9A, 0x53, 0x1C, 0x93, 0x68, 0x68, 0x10, 0x5F, 0x90, 0x93, 0x58, 0x95, 0x18, 0x93,
        0x94, 0x59, 0x92, 0x9B, 0x58, 0x50, 0x1C, 0x93, 0x9C, 0x51, 0x10, 0x9F, 0x9B, 0x59, 0x5C, 0x5C,
        0x5C, 0x92, 0x9A, 0x98, 0xCD, 0x11, 0x9C, 0x9A, 0x9E, 0x9F, 0xAA, 0x10, 0xEA, 0xC9, 0xEA, 0x58,
        0x94, 0x99, 0x98, 0xC3, 0xC0, 0x10, 0x00, 0xB4, 0x79, 0x8D, 0x53, 0x5A, 0x5A, 0x9B, 0x83, 0x92,
        0x77, 0x50, 0x54, 0x64, 0xB0, 0xA7, 0xAB, 0xB7, 0x42, 0x78, 0xA4, 0x6F, 0xE4, 0xD1, 0x59, 0x3E,
        0x9E, 0x47, 0x1B, 0x75, 0x14, 0x9C, 0x23, 0x83, 0x3C, 0x7D, 0x14, 0xA2, 0x82, 0xFC, 0x9D, 0x80,
        0x5C, 0xB0, 0xE3, 0x18, 0xAA, 0x80, 0x8E, 0xFB, 0xE0, 0x20, 0xE0, 0xA8, 0x10, 0x12, 0xA9, 0xE0,
        0x1E, 0xE4, 0x18, 0x1C, 0xA5, 0x10, 0xE2, 0x1A, 0xE4, 0x18, 0xC5, 0xC0, 0xD0, 0x02, 0x94, 0xDC,
        0x0A, 0x94, 0x5C, 0xE0, 0x20, 0x1A, 0xAE, 0x10, 0xE4, 0xEA, 0xEB, 0x18, 0x0C, 0x94, 0x50, 0x08,
        0xF0, 0x07, 0x22, 0x9F, 0x60, 0xEF, 0x50, 0x45, 0x00
    };

    private class SotrMipPreset
    {
        public int BaseArgb;
        public float[] GuideCoords;
        public float[] BandCoords;
        public int[] PassWidths;
        public int[] PassArgbs;
        public int CoreArgb;
        public string TagPath;
        public string PrimaryFont;
        public string FallbackFont;
        public float[] SpanMetrics;
        public string[] SpanGlyphs;
    }

    private static SotrMipPreset LoadSotrMipPreset()
    {
        using (var ms = new MemoryStream(SotrPresetBlob))
        using (var ds = new DeflateStream(ms, CompressionMode.Decompress))
        using (var br = new BinaryReader(ds, Encoding.UTF8))
        {
            var p = new SotrMipPreset();
            p.BaseArgb = br.ReadInt32();
            p.GuideCoords = new float[6];
            for (int i = 0; i < 6; i++) p.GuideCoords[i] = br.ReadSingle();
            p.BandCoords = new float[12];
            for (int i = 0; i < 12; i++) p.BandCoords[i] = br.ReadSingle();
            p.PassWidths = new int[5];
            p.PassArgbs = new int[5];
            for (int i = 0; i < 5; i++)
            {
                p.PassWidths[i] = br.ReadInt32();
                p.PassArgbs[i] = br.ReadInt32();
            }
            p.CoreArgb = br.ReadInt32();
            p.TagPath = br.ReadString();
            p.PrimaryFont = br.ReadString();
            p.FallbackFont = br.ReadString();
            p.SpanMetrics = new float[9];
            p.SpanGlyphs = new string[3];
            for (int i = 0; i < 3; i++)
            {
                p.SpanMetrics[i * 3] = br.ReadSingle();
                p.SpanMetrics[i * 3 + 1] = br.ReadSingle();
                p.SpanMetrics[i * 3 + 2] = br.ReadSingle();
                p.SpanGlyphs[i] = br.ReadString();
            }
            return p;
        }
    }

    private static void AppendVectorSpan(GraphicsPath gp, string text, FontFamily fam, int style, float emSize, float cx, float cy, float tracking)
    {
        using (var tmp = new GraphicsPath())
        {
            float curX = 0f;
            StringFormat sf = StringFormat.GenericTypographic;
            for (int i = 0; i < text.Length; i++)
            {
                string ch = text.Substring(i, 1);
                if (ch == " ")
                {
                    curX += emSize * 0.28f + tracking;
                    continue;
                }
                using (var cg = new GraphicsPath())
                {
                    cg.AddString(ch, fam, style, emSize, new PointF(curX, 0f), sf);
                    RectangleF b = cg.GetBounds();
                    tmp.AddPath(cg, false);
                    curX += (b.Width > 0 ? b.Right - curX : emSize * 0.24f) + tracking;
                }
            }
            RectangleF tb = tmp.GetBounds();
            using (var m = new Matrix())
            {
                m.Translate(cx - (tb.Left + tb.Width / 2f), cy - (tb.Top + tb.Height / 2f));
                tmp.Transform(m);
            }
            gp.AddPath(tmp, false);
        }
    }

    private static byte[] RebuildSotrMipChain(BitmSub rb, SotrMipPreset spec)
    {
        int sw = rb.W * 2;
        int sh = rb.H * 2;
        byte[] rgba;

        using (var super = new Bitmap(sw, sh, PixelFormat.Format32bppArgb))
        {
            using (Graphics g = Graphics.FromImage(super))
            {
                g.Clear(Color.Black);
                g.SmoothingMode = SmoothingMode.AntiAlias;
                g.InterpolationMode = InterpolationMode.HighQualityBicubic;

                using (var guidePen = new Pen(Color.FromArgb(spec.BaseArgb), 3.2f))
                {
                    for (int i = 0; i < 3; i++)
                    {
                        float xPad = spec.GuideCoords[i * 2];
                        float yPos = spec.GuideCoords[i * 2 + 1];
                        g.DrawLine(guidePen, xPad, yPos, sw - xPad, yPos);
                    }
                }

                FontFamily fam;
                try { fam = new FontFamily(spec.PrimaryFont); }
                catch { fam = new FontFamily(spec.FallbackFont); }

                try
                {
                    using (var gp = new GraphicsPath())
                    {
                        AppendVectorSpan(gp, spec.SpanGlyphs[0], fam, (int)FontStyle.Regular, spec.SpanMetrics[0], sw / 2f, spec.SpanMetrics[1], spec.SpanMetrics[2]);
                        for (int i = 0; i < 2; i++)
                        {
                            float bx = spec.BandCoords[i * 3];
                            float by = spec.BandCoords[i * 3 + 1];
                            float bh = spec.BandCoords[i * 3 + 2];
                            gp.AddRectangle(new RectangleF(bx, by - bh, sw - bx * 2f, bh * 2f));
                        }
                        for (int i = 1; i < 3; i++)
                        {
                            AppendVectorSpan(gp, spec.SpanGlyphs[i], fam, (int)FontStyle.Regular, spec.SpanMetrics[i * 3], sw / 2f, spec.SpanMetrics[i * 3 + 1], spec.SpanMetrics[i * 3 + 2]);
                        }
                        for (int i = 2; i < 4; i++)
                        {
                            float bx = spec.BandCoords[i * 3];
                            float by = spec.BandCoords[i * 3 + 1];
                            float bh = spec.BandCoords[i * 3 + 2];
                            gp.AddRectangle(new RectangleF(bx, by - bh, sw - bx * 2f, bh * 2f));
                        }

                        for (int i = 0; i < spec.PassWidths.Length; i++)
                        {
                            using (var p = new Pen(Color.FromArgb(spec.PassArgbs[i]), spec.PassWidths[i]))
                            {
                                p.LineJoin = LineJoin.Round;
                                p.StartCap = LineCap.Round;
                                p.EndCap = LineCap.Round;
                                g.DrawPath(p, gp);
                            }
                        }
                        using (var fill = new SolidBrush(Color.FromArgb(spec.CoreArgb)))
                        {
                            g.FillPath(fill, gp);
                        }
                    }
                }
                finally
                {
                    fam.Dispose();
                }
            }

            using (var dst = new Bitmap(rb.W, rb.H, PixelFormat.Format32bppArgb))
            {
                using (Graphics gd = Graphics.FromImage(dst))
                {
                    gd.InterpolationMode = InterpolationMode.HighQualityBicubic;
                    gd.PixelOffsetMode = PixelOffsetMode.HighQuality;
                    gd.DrawImage(super, new Rectangle(0, 0, rb.W, rb.H), new Rectangle(0, 0, sw, sh), GraphicsUnit.Pixel);
                }
                BitmapData bd = dst.LockBits(new Rectangle(0, 0, rb.W, rb.H), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
                byte[] bgra = new byte[rb.W * rb.H * 4];
                Marshal.Copy(bd.Scan0, bgra, 0, bgra.Length);
                dst.UnlockBits(bd);

                rgba = new byte[bgra.Length];
                for (int p = 0; p < bgra.Length; p += 4)
                {
                    rgba[p]     = bgra[p + 2];
                    rgba[p + 1] = bgra[p + 1];
                    rgba[p + 2] = bgra[p];
                    rgba[p + 3] = 255;
                }
            }
        }

        using (var msTex = new MemoryStream((int)rb.PSize))
        {
            byte[] topEnc = EncodeSurface(rgba, rb.W, rb.H, rb.Fmt);
            msTex.Write(topEnc, 0, topEnc.Length);
            for (int mIdx = 1; mIdx <= rb.Mips; mIdx++)
            {
                int mw = Math.Max(1, rb.W >> mIdx);
                int mh = Math.Max(1, rb.H >> mIdx);
                byte[] mRgba = ResizeCatmullRomRgba(rgba, rb.W, rb.H, mw, mh);
                byte[] mEnc = EncodeSurface(mRgba, mw, mh, rb.Fmt);
                msTex.Write(mEnc, 0, mEnc.Length);
            }
            byte[] blob = msTex.ToArray();
            if (blob.Length != (int)rb.PSize)
                throw new Exception("Encoded texture size mismatch: " + blob.Length + " != " + rb.PSize);
            return blob;
        }
    }

    private static Dictionary<string, BitmSub> ScanBitms(byte[] meta, bool is64, HashSet<string> wantTags)
    {
        var res = new Dictionary<string, BitmSub>(StringComparer.Ordinal);
        if (!is64)
        {
            uint bp = ReadU32(meta, 0);
            uint tc = ReadU32(meta, 12);
            int arrRel = (int)(bp - BLAM_BASE);
            for (uint i = 0; i < tc; i++)
            {
                int tOff = arrRel + (int)i * 32;
                if (ReadAscii4(meta, tOff) != "mtib") continue;
                string nm = ReadCStringLatin1(meta, (int)(ReadU32(meta, tOff + 16) - BLAM_BASE));
                if (!wantTags.Contains(nm)) continue;
                int dp = (int)(ReadU32(meta, tOff + 20) - BLAM_BASE);
                uint bc = ReadU32(meta, dp + 0x60);
                uint bptr = ReadU32(meta, dp + 0x64);
                if (bc == 0 || !IsValidMetaRange(bptr, 48, meta.Length)) continue;
                int sOff = (int)(bptr - BLAM_BASE);
                res[nm] = new BitmSub {
                    W = ReadU16(meta, sOff + 4),
                    H = ReadU16(meta, sOff + 6),
                    Fmt = ReadU16(meta, sOff + 12),
                    Mips = ReadU16(meta, sOff + 20),
                    POff = ReadU32(meta, sOff + 24),
                    PSize = ReadU32(meta, sOff + 28)
                };
            }
        }
        else
        {
            ulong bp = ReadU64(meta, 0);
            uint tc = ReadU32(meta, 16);
            int arrRel = (int)(bp - BLAM_BASE);
            for (uint i = 0; i < tc; i++)
            {
                int tOff = arrRel + (int)i * 40;
                if (ReadAscii4(meta, tOff) != "mtib") continue;
                string nm = ReadCStringLatin1(meta, (int)(ReadU64(meta, tOff + 16) - BLAM_BASE));
                if (!wantTags.Contains(nm)) continue;
                int dp = (int)(ReadU64(meta, tOff + 24) - BLAM_BASE);
                for (int toff = 0x58; toff < 0x80; toff += 4)
                {
                    uint bc = ReadU32(meta, dp + toff);
                    ulong bptr = ReadU64(meta, dp + toff + 4);
                    if (bc >= 1 && bc <= 64 && IsValidMetaRange(bptr, 48, meta.Length))
                    {
                        int sOff = (int)(bptr - BLAM_BASE);
                        if (ReadAscii4(meta, sOff) == "mtib")
                        {
                            res[nm] = new BitmSub {
                                W = ReadU16(meta, sOff + 4),
                                H = ReadU16(meta, sOff + 6),
                                Fmt = ReadU16(meta, sOff + 12),
                                Mips = ReadU16(meta, sOff + 20),
                                POff = ReadU32(meta, sOff + 24),
                                PSize = ReadU32(meta, sOff + 28)
                            };
                            break;
                        }
                    }
                }
            }
        }
        return res;
    }

    private class Perm32
    {
        public uint Sz, Flg, Off;
        public byte[] Mouth;
    }

    private class Perm64
    {
        public long PermFileOff;
        public uint Sz, Flg, Off;
        public long MouthFileOff;
        public int MouthCap;
    }

    private static Dictionary<string, List<List<Perm32>>> ParseSnd32(byte[] meta)
    {
        var snds = new Dictionary<string, List<List<Perm32>>>(StringComparer.Ordinal);
        uint bp = ReadU32(meta, 0);
        uint tc = ReadU32(meta, 12);
        int arrRel = (int)(bp - BLAM_BASE);
        for (uint i = 0; i < tc; i++)
        {
            int tOff = arrRel + (int)i * 32;
            if (ReadAscii4(meta, tOff) != "!dns") continue;
            string nm = ReadCStringLatin1(meta, (int)(ReadU32(meta, tOff + 16) - BLAM_BASE));
            int d = (int)(ReadU32(meta, tOff + 20) - BLAM_BASE);
            uint pc = ReadU32(meta, d + 0x98);
            uint pp = ReadU32(meta, d + 0x9C);
            if (pc == 0 || pp < BLAM_BASE || pp >= BLAM_BASE + (ulong)meta.Length) continue;
            var prList = new List<List<Perm32>>((int)pc);
            for (uint pi = 0; pi < pc; pi++)
            {
                int prBase = (int)(pp - BLAM_BASE) + (int)pi * 72;
                uint mc = ReadU32(meta, prBase + 0x3C);
                uint mp = ReadU32(meta, prBase + 0x40);
                var perms = new List<Perm32>();
                if (mc > 0 && mp >= BLAM_BASE && mp < BLAM_BASE + (ulong)meta.Length)
                {
                    for (uint mi = 0; mi < mc; mi++)
                    {
                        int pb = (int)(mp - BLAM_BASE) + (int)mi * 124;
                        uint sSz = ReadU32(meta, pb + 0x40);
                        uint sFlg = ReadU32(meta, pb + 0x44);
                        uint sOff = ReadU32(meta, pb + 0x48);
                        uint mSz = ReadU32(meta, pb + 0x54);
                        uint mPtr = ReadU32(meta, pb + 0x60);
                        byte[] mb = null;
                        if (mSz > 0 && mPtr >= BLAM_BASE && mPtr + mSz <= BLAM_BASE + (ulong)meta.Length)
                        {
                            mb = new byte[mSz];
                            Buffer.BlockCopy(meta, (int)(mPtr - BLAM_BASE), mb, 0, (int)mSz);
                        }
                        perms.Add(new Perm32 { Sz = sSz, Flg = sFlg, Off = sOff, Mouth = mb });
                    }
                }
                prList.Add(perms);
            }
            snds[nm] = prList;
        }
        return snds;
    }

    private static Dictionary<string, List<List<Perm64>>> ParseSnd64(byte[] meta, uint idxOff)
    {
        var snds = new Dictionary<string, List<List<Perm64>>>(StringComparer.Ordinal);
        ulong bp = ReadU64(meta, 0);
        uint tc = ReadU32(meta, 16);
        int arrRel = (int)(bp - BLAM_BASE);
        int[] strides = new int[] { 76, 80, 84, 72 };

        for (uint i = 0; i < tc; i++)
        {
            int tOff = arrRel + (int)i * 40;
            if (ReadAscii4(meta, tOff) != "!dns") continue;
            string nm = ReadCStringLatin1(meta, (int)(ReadU64(meta, tOff + 16) - BLAM_BASE));
            int d = (int)(ReadU64(meta, tOff + 24) - BLAM_BASE);
            uint pc = 0; ulong pp = 0;
            for (int toff = 0x98; toff < 0xB8; toff += 4)
            {
                uint ct = ReadU32(meta, d + toff);
                ulong pt = ReadU64(meta, d + toff + 4);
                if (ct >= 1 && ct <= 16 && pt >= BLAM_BASE && pt < BLAM_BASE + (ulong)meta.Length)
                {
                    pc = ct; pp = pt; break;
                }
            }
            if (pc == 0) continue;

            int prStride = 76;
            if (pc > 1)
            {
                foreach (int stTry in strides)
                {
                    bool ok = true;
                    for (uint pi = 0; pi < pc; pi++)
                    {
                        int prBase = (int)(pp - BLAM_BASE) + (int)pi * stTry;
                        if (prBase + 0x58 > meta.Length) { ok = false; break; }
                        bool foundPm = false;
                        for (int t2 = 0x38; t2 < 0x54; t2 += 4)
                        {
                            uint mct = ReadU32(meta, prBase + t2);
                            ulong mpt = ReadU64(meta, prBase + t2 + 4);
                            if (mct >= 1 && mct <= 64 && mpt >= BLAM_BASE && mpt < BLAM_BASE + (ulong)meta.Length)
                            {
                                foundPm = true; break;
                            }
                        }
                        if (!foundPm) { ok = false; break; }
                    }
                    if (ok) { prStride = stTry; break; }
                }
            }

            var prList = new List<List<Perm64>>((int)pc);
            for (uint pi = 0; pi < pc; pi++)
            {
                int prBase = (int)(pp - BLAM_BASE) + (int)pi * prStride;
                uint mc = 0; ulong mp = 0;
                for (int t2 = 0x38; t2 < 0x54; t2 += 4)
                {
                    uint mct = ReadU32(meta, prBase + t2);
                    ulong mpt = ReadU64(meta, prBase + t2 + 4);
                    if (mct >= 1 && mct <= 64 && mpt >= BLAM_BASE && mpt < BLAM_BASE + (ulong)meta.Length)
                    {
                        mc = mct; mp = mpt; break;
                    }
                }
                var perms = new List<Perm64>();
                if (mc > 0)
                {
                    for (uint mi = 0; mi < mc; mi++)
                    {
                        int pb = (int)(mp - BLAM_BASE) + (int)mi * 152;
                        long permFileOff = (long)idxOff + pb;
                        uint sSz = ReadU32(meta, pb + 0x44);
                        uint sFlg = ReadU32(meta, pb + 0x48);
                        uint sOff = ReadU32(meta, pb + 0x4C);
                        uint mSz = ReadU32(meta, pb + 0x60);
                        ulong mPtr = ReadU64(meta, pb + 0x6C);
                        long mFileOff = (mSz > 0 && mPtr >= BLAM_BASE && mPtr + mSz <= BLAM_BASE + (ulong)meta.Length)
                            ? ((long)idxOff + (long)(mPtr - BLAM_BASE)) : 0L;
                        perms.Add(new Perm64 {
                            PermFileOff = permFileOff,
                            Sz = sSz, Flg = sFlg, Off = sOff,
                            MouthFileOff = mFileOff, MouthCap = (int)mSz
                        });
                    }
                }
                prList.Add(perms);
            }
            snds[nm] = prList;
        }
        return snds;
    }

    // ----------------- EXE Patcher -----------------
    private static void ApplyExeHunks(string exePath, IList hunks)
    {
        byte[] exe = File.ReadAllBytes(exePath);
        var resolved = new List<Tuple<int, byte[], string>>();
        foreach (Dictionary<string, object> h in hunks)
        {
            int off = Convert.ToInt32(h["offset"]);
            string name = (string)h["name"];
            byte[] orig = ParseHex((string)h["orig"]);
            byte[] patch = ParseHex((string)h["patch"]);
            if (MatchAt(exe, off, orig) || MatchAt(exe, off, patch))
            {
                resolved.Add(Tuple.Create(off, patch, name));
            }
            else
            {
                int uo = FindUnique(exe, orig);
                int up = FindUnique(exe, patch);
                if (uo >= 0) resolved.Add(Tuple.Create(uo, patch, name));
                else if (up >= 0) resolved.Add(Tuple.Create(up, patch, name));
                else throw new Exception("StubbsTheZombie.exe signature mismatch for hunk '" + name + "' at 0x" + off.ToString("X"));
            }
        }
        foreach (var r in resolved) Buffer.BlockCopy(r.Item2, 0, exe, r.Item1, r.Item2.Length);
        string tmp = exePath + ".plpatch.tmp";
        File.WriteAllBytes(tmp, exe);
        File.Copy(tmp, exePath, true);
        File.Delete(tmp);
    }

    // ----------------- Compact Backup & Bit-Exact Restore -----------------
    private static void SaveSlice(FileStream mapFs, FileStream sliceFs, long mapOff, int len, List<long[]> saved)
    {
        byte[] buf = new byte[len];
        mapFs.Seek(mapOff, SeekOrigin.Begin);
        ReadExact(mapFs, buf, 0, len);
        long sliceOff = sliceFs.Position;
        sliceFs.Write(buf, 0, len);
        saved.Add(new long[] { mapOff, sliceOff, len });
    }

    private static void RestoreMapsFromBackup(string gameDir, string backupDir)
    {
        string bJsonPath = Path.Combine(backupDir, "maps64_backup.json");
        string bBinPath = Path.Combine(backupDir, "maps64_orig_slices.bin");
        if (!File.Exists(bJsonPath) || !File.Exists(bBinPath))
            throw new Exception("Backup files not found in " + backupDir);

        var jss = new JavaScriptSerializer();
        jss.MaxJsonLength = int.MaxValue;
        var backupMeta = jss.Deserialize<Dictionary<string, object>>(File.ReadAllText(bJsonPath, Encoding.UTF8));

        using (var sliceFs = new FileStream(bBinPath, FileMode.Open, FileAccess.Read, FileShare.Read))
        {
            foreach (var kv in backupMeta)
            {
                string mapPath = Path.Combine(gameDir, "maps64", kv.Key);
                if (!File.Exists(mapPath)) continue;
                var info = (Dictionary<string, object>)kv.Value;
                long origSize = Convert.ToInt64(info["orig_file_size"]);
                var slices = (IList)info["slices"];

                using (var mapFs = new FileStream(mapPath, FileMode.Open, FileAccess.ReadWrite, FileShare.None))
                {
                    foreach (IList sl in slices)
                    {
                        long mapOff = Convert.ToInt64(sl[0]);
                        long sliceOff = Convert.ToInt64(sl[1]);
                        int len = Convert.ToInt32(sl[2]);
                        byte[] buf = new byte[len];
                        sliceFs.Seek(sliceOff, SeekOrigin.Begin);
                        ReadExact(sliceFs, buf, 0, len);
                        mapFs.Seek(mapOff, SeekOrigin.Begin);
                        mapFs.Write(buf, 0, len);
                    }
                    if (mapFs.Length != origSize) mapFs.SetLength(origSize);
                }
            }
        }
    }

    private class AudioPatchJob
    {
        public long RemPermOff;
        public uint DonorOff;
        public uint SampleSz;
        public long RemMouthOff;
        public int RemMouthCap;
        public byte[] DonorMouth;
    }

    private class MapWorkPlan
    {
        public string MapName;
        public string DonorMapPath;
        public string RemMapPath;
        public Dictionary<string, BitmSub> RemBitms;
        public List<AudioPatchJob> AudioJobs;
    }

    // ----------------- Main Entry Point -----------------
    public static void Run(string mode, string gameDir, string donorDir, string patchDir)
    {
        string backupDir = Path.Combine(gameDir, "backup_before_pl");
        string exePath = Path.Combine(gameDir, "StubbsTheZombie.exe");
        string locPath = Path.Combine(gameDir, "localization", "localization.bin");

        if (!File.Exists(exePath) || !File.Exists(locPath))
            throw new Exception("Target folder is not a valid Stubbs the Zombie (2021 Remaster) installation.");

        if (mode == "uninstall")
        {
            if (!Directory.Exists(backupDir))
                throw new Exception("Folder backup_before_pl not found. Polish localization may already be uninstalled.");

            Console.WriteLine("  [1/3] Przywracanie plikow StubbsTheZombie.exe i localization.bin...");
            string exeBak = Path.Combine(backupDir, "StubbsTheZombie.exe.bak");
            string locBak = Path.Combine(backupDir, "localization.bin.bak");
            if (File.Exists(exeBak)) File.Copy(exeBak, exePath, true);
            if (File.Exists(locBak)) File.Copy(locBak, locPath, true);

            Console.WriteLine("  [2/3] Przywracanie oryginalnych map maps64\\*.map...");
            RestoreMapsFromBackup(gameDir, backupDir);

            Console.WriteLine("  [3/3] Usuwanie kopii zapasowej backup_before_pl...");
            Directory.Delete(backupDir, true);
            return;
        }

        var jss = new JavaScriptSerializer();
        jss.MaxJsonLength = int.MaxValue;
        var cfg = jss.Deserialize<Dictionary<string, object>>(File.ReadAllText(Path.Combine(patchDir, "patch_data.json"), Encoding.UTF8));

        var reqMaps = new List<string>();
        foreach (object o in (IList)cfg["required_maps"]) reqMaps.Add((string)o);
        var direct4 = new HashSet<string>(StringComparer.Ordinal);
        foreach (object o in (IList)cfg["direct_4_ui"]) direct4.Add((string)o);
        var all22 = new HashSet<string>(direct4, StringComparer.Ordinal);
        foreach (object o in (IList)cfg["upscale_18"]) all22.Add((string)o);
        SotrMipPreset sotrPreset = LoadSotrMipPreset();
        string sotrTag = sotrPreset.TagPath;
        var remTargetTags = new HashSet<string>(all22, StringComparer.Ordinal);
        remTargetTags.Add(sotrTag);
        var exeHunks = (IList)cfg["exe_hunks"];
        var stringsSpec = (IList)cfg["strings_876"];

        string backupJsonPath = Path.Combine(backupDir, "maps64_backup.json");
        bool isFresh = !File.Exists(backupJsonPath);
        Directory.CreateDirectory(backupDir);
        string exeBakPath = Path.Combine(backupDir, "StubbsTheZombie.exe.bak");
        string locBakPath = Path.Combine(backupDir, "localization.bin.bak");

        if (!isFresh)
        {
            Console.WriteLine("  [1/4] Wykryto poprzednia instalacje - przywracanie czystych plikow przed zmiana wariantu...");
            File.Copy(exeBakPath, exePath, true);
            File.Copy(locBakPath, locPath, true);
            RestoreMapsFromBackup(gameDir, backupDir);
        }
        else
        {
            Console.WriteLine("  [1/4] Analiza map i tworzenie kompaktowej kopii zapasowej...");
        }

        // Load all 13 donor map metadata once and pre-index all 22 localized texture sources
        // (some UI textures exist only in Donor\maps\ui.map while Remaster includes them in every map)
        var donorMetaCache = new Dictionary<string, MapMeta>(StringComparer.OrdinalIgnoreCase);
        var donorBitmSrc = new Dictionary<string, Tuple<string, BitmSub>>(StringComparer.Ordinal);
        foreach (string mapName in reqMaps)
        {
            string donorMapPath = Path.Combine(donorDir, "maps", mapName);
            if (!File.Exists(donorMapPath)) throw new Exception("Missing donor map: " + donorMapPath);
            MapMeta dm = LoadMapMeta(donorMapPath);
            donorMetaCache[mapName] = dm;
            foreach (var kv in ScanBitms(dm.Meta, false, all22))
            {
                if (!donorBitmSrc.ContainsKey(kv.Key))
                    donorBitmSrc[kv.Key] = Tuple.Create(donorMapPath, kv.Value);
            }
        }
        if (donorBitmSrc.Count != all22.Count)
            throw new Exception("Expected " + all22.Count + " localized textures in donor maps, found " + donorBitmSrc.Count);

        // Phase 1 (read-only on game files): analyze all 13 maps and commit full backup BEFORE modifying any game file
        var workPlans = new List<MapWorkPlan>(reqMaps.Count);
        var backupMeta = isFresh ? new Dictionary<string, object>() : null;
        FileStream sliceFs = isFresh
            ? new FileStream(Path.Combine(backupDir, "maps64_orig_slices.bin"), FileMode.Create, FileAccess.Write, FileShare.None)
            : null;
        byte[] cmpBuf1 = null;
        byte[] cmpBuf2 = null;

        try
        {
            if (isFresh)
            {
                File.Copy(exePath, exeBakPath, true);
                File.Copy(locPath, locBakPath, true);
            }

            foreach (string mapName in reqMaps)
            {
                string donorMapPath = Path.Combine(donorDir, "maps", mapName);
                string remMapPath = Path.Combine(gameDir, "maps64", mapName);
                if (!File.Exists(remMapPath)) throw new Exception("Missing remaster map: " + remMapPath);

                MapMeta dMeta = donorMetaCache[mapName];
                MapMeta rMeta = LoadMapMeta(remMapPath);
                var rBitms = ScanBitms(rMeta.Meta, true, remTargetTags);
                var audioJobs = new List<AudioPatchJob>();
                bool needAudioScan = isFresh || (mode == "install_full");

                using (var dFs = new FileStream(donorMapPath, FileMode.Open, FileAccess.Read, FileShare.Read))
                using (var rFs = new FileStream(remMapPath, FileMode.Open, FileAccess.Read, FileShare.Read))
                {
                    var slices = isFresh ? new List<long[]>() : null;
                    if (isFresh) SaveSlice(rFs, sliceFs, 0, 24, slices);

                    if (needAudioScan)
                    {
                        var dSnd = ParseSnd32(dMeta.Meta);
                        var rSnd = ParseSnd64(rMeta.Meta, rMeta.IdxOff);
                        var commonNames = new List<string>();
                        foreach (var k in dSnd.Keys) if (rSnd.ContainsKey(k)) commonNames.Add(k);
                        commonNames.Sort(StringComparer.Ordinal);

                        foreach (string nm in commonNames)
                        {
                            var pr1 = dSnd[nm];
                            var pr2 = rSnd[nm];
                            if (pr1.Count != pr2.Count) continue;
                            for (int pi = 0; pi < pr1.Count; pi++)
                            {
                                var p1List = pr1[pi];
                                var p2List = pr2[pi];
                                if (p1List.Count != p2List.Count) continue;
                                for (int mi = 0; mi < p1List.Count; mi++)
                                {
                                    var p1 = p1List[mi];
                                    var p2 = p2List[mi];
                                    if (p1.Sz == 0 || p1.Flg != 0 || p2.Flg != 0) continue;

                                    bool diff = (p1.Sz != p2.Sz);
                                    if (!diff)
                                    {
                                        int sz = (int)p1.Sz;
                                        cmpBuf1 = EnsureBuffer(cmpBuf1, sz);
                                        cmpBuf2 = EnsureBuffer(cmpBuf2, sz);
                                        dFs.Seek(p1.Off, SeekOrigin.Begin);
                                        ReadExact(dFs, cmpBuf1, 0, sz);
                                        rFs.Seek(p2.Off, SeekOrigin.Begin);
                                        ReadExact(rFs, cmpBuf2, 0, sz);
                                        diff = !BytesEqualRange(cmpBuf1, cmpBuf2, sz);
                                    }
                                    if (!diff) continue;

                                    if (isFresh)
                                    {
                                        SaveSlice(rFs, sliceFs, p2.PermFileOff + 0x44, 12, slices);
                                        if (p2.MouthFileOff > 0 && p2.MouthCap > 0 && p1.Mouth != null && p1.Mouth.Length > 0)
                                        {
                                            SaveSlice(rFs, sliceFs, p2.PermFileOff + 0x60, 4, slices);
                                            SaveSlice(rFs, sliceFs, p2.MouthFileOff, p2.MouthCap, slices);
                                        }
                                    }

                                    if (mode == "install_full")
                                    {
                                        audioJobs.Add(new AudioPatchJob {
                                            RemPermOff = p2.PermFileOff,
                                            DonorOff = p1.Off,
                                            SampleSz = p1.Sz,
                                            RemMouthOff = p2.MouthFileOff,
                                            RemMouthCap = p2.MouthCap,
                                            DonorMouth = p1.Mouth
                                        });
                                    }
                                }
                            }
                        }
                    }

                    if (isFresh)
                    {
                        foreach (var kv in rBitms)
                        {
                            if (!donorBitmSrc.ContainsKey(kv.Key) && kv.Key != sotrTag) continue;
                            SaveSlice(rFs, sliceFs, kv.Value.POff, (int)kv.Value.PSize, slices);
                        }
                        backupMeta[mapName] = new Dictionary<string, object> {
                            { "orig_file_size", rFs.Length },
                            { "slices", slices }
                        };
                    }
                }

                workPlans.Add(new MapWorkPlan {
                    MapName = mapName,
                    DonorMapPath = donorMapPath,
                    RemMapPath = remMapPath,
                    RemBitms = rBitms,
                    AudioJobs = audioJobs
                });
            }
        }
        finally
        {
            if (sliceFs != null) sliceFs.Dispose();
        }

        if (isFresh)
        {
            string tmpJson = backupJsonPath + ".tmp";
            File.WriteAllText(tmpJson, jss.Serialize(backupMeta), Encoding.UTF8);
            File.Copy(tmpJson, backupJsonPath, true);
            File.Delete(tmpJson);
        }

        // Phase 2: backup is now atomically committed; apply localization.bin, EXE hunks, textures, and audio
        Console.WriteLine("  [2/4] Przenoszenie tekstow (384 linie z wydania 2005 + 492 linie remastera i napisow) oraz aktualizacja EXE...");
        BuildLocalizationBin(locBakPath, locPath, donorMetaCache, stringsSpec);
        ApplyExeHunks(exePath, exeHunks);

        Console.WriteLine("  [3/4] Przenoszenie i skalowanie 22 polskich tekstur oraz zapisywanie map...");
        var encodedTexCache = new Dictionary<string, byte[]>(StringComparer.Ordinal);
        byte[] sotrEncBlob = null;
        byte[] ioBuf = null;

        using (var sha1 = SHA1.Create())
        {
            for (int mapIdx = 0; mapIdx < workPlans.Count; mapIdx++)
            {
                MapWorkPlan plan = workPlans[mapIdx];
                int mapNum = mapIdx + 1;

                using (var dFs = new FileStream(plan.DonorMapPath, FileMode.Open, FileAccess.Read, FileShare.Read))
                using (var rFs = new FileStream(plan.RemMapPath, FileMode.Open, FileAccess.ReadWrite, FileShare.None))
                {
                    // Port localized textures for this map
                    foreach (var kv in plan.RemBitms)
                    {
                        string tName = kv.Key;
                        BitmSub rb = kv.Value;
                        if (tName == sotrTag)
                        {
                            if (sotrEncBlob == null || sotrEncBlob.Length != (int)rb.PSize)
                                sotrEncBlob = RebuildSotrMipChain(rb, sotrPreset);
                            rFs.Seek(rb.POff, SeekOrigin.Begin);
                            rFs.Write(sotrEncBlob, 0, sotrEncBlob.Length);
                            continue;
                        }
                        Tuple<string, BitmSub> dSrc;
                        if (!donorBitmSrc.TryGetValue(tName, out dSrc)) continue;

                        byte[] encBlob;
                        if (!encodedTexCache.TryGetValue(tName, out encBlob))
                        {
                            BitmSub db = dSrc.Item2;
                            byte[] rawPl = new byte[db.PSize];
                            using (var tSrcFs = new FileStream(dSrc.Item1, FileMode.Open, FileAccess.Read, FileShare.Read))
                            {
                                tSrcFs.Seek(db.POff, SeekOrigin.Begin);
                                ReadExact(tSrcFs, rawPl, 0, (int)db.PSize);
                            }

                            if (direct4.Contains(tName))
                            {
                                if (db.PSize != rb.PSize)
                                    throw new Exception("Direct UI texture size mismatch for " + tName);
                                encBlob = rawPl;
                            }
                            else
                            {
                                byte[] rgba1 = DecodeDxtToRgba(rawPl, db.W, db.H, db.Fmt);
                                byte[] upRgba = ResizeCatmullRomRgba(rgba1, db.W, db.H, rb.W, rb.H);
                                byte[] topEnc = EncodeSurface(upRgba, rb.W, rb.H, rb.Fmt);
                                if (topEnc.Length + rawPl.Length == (int)rb.PSize && db.Fmt == rb.Fmt)
                                {
                                    encBlob = new byte[rb.PSize];
                                    Buffer.BlockCopy(topEnc, 0, encBlob, 0, topEnc.Length);
                                    Buffer.BlockCopy(rawPl, 0, encBlob, topEnc.Length, rawPl.Length);
                                }
                                else
                                {
                                    using (var msTex = new MemoryStream((int)rb.PSize))
                                    {
                                        msTex.Write(topEnc, 0, topEnc.Length);
                                        for (int mIdx = 1; mIdx <= rb.Mips; mIdx++)
                                        {
                                            int mw = Math.Max(1, rb.W >> mIdx);
                                            int mh = Math.Max(1, rb.H >> mIdx);
                                            byte[] mRgba = ResizeCatmullRomRgba(upRgba, rb.W, rb.H, mw, mh);
                                            byte[] mEnc = EncodeSurface(mRgba, mw, mh, rb.Fmt);
                                            msTex.Write(mEnc, 0, mEnc.Length);
                                        }
                                        encBlob = msTex.ToArray();
                                    }
                                    if (encBlob.Length != (int)rb.PSize)
                                        throw new Exception("Encoded texture size mismatch for " + tName + ": " + encBlob.Length + " != " + rb.PSize);
                                }
                            }
                            encodedTexCache[tName] = encBlob;
                        }

                        rFs.Seek(rb.POff, SeekOrigin.Begin);
                        rFs.Write(encBlob, 0, encBlob.Length);
                    }

                    int shownTexCount = plan.RemBitms.ContainsKey(sotrTag) ? (plan.RemBitms.Count - 1) : plan.RemBitms.Count;
                    // Port Audio & Lip-Sync (streaming via reusable ioBuf, zero clip heap retention)
                    if (mode == "install_full" && plan.AudioJobs.Count > 0)
                    {
                        Console.WriteLine("        (" + mapNum + "/" + workPlans.Count + ") " + plan.MapName + " (" + plan.AudioJobs.Count + " kwestii, " + shownTexCount + " tekstur)...");
                        long appendPos = rFs.Length;
                        int pad0 = (int)((MAP_ALIGN - (appendPos % MAP_ALIGN)) % MAP_ALIGN);
                        if (pad0 > 0)
                        {
                            rFs.Seek(appendPos, SeekOrigin.Begin);
                            rFs.Write(ZeroPad512, 0, pad0);
                            appendPos += pad0;
                        }

                        var mapDedup = new Dictionary<string, uint>(StringComparer.Ordinal);
                        foreach (var job in plan.AudioJobs)
                        {
                            int sz = (int)job.SampleSz;
                            ioBuf = EnsureBuffer(ioBuf, sz);
                            dFs.Seek(job.DonorOff, SeekOrigin.Begin);
                            ReadExact(dFs, ioBuf, 0, sz);

                            string hashKey = Convert.ToBase64String(sha1.ComputeHash(ioBuf, 0, sz));
                            uint targetOff;
                            if (!mapDedup.TryGetValue(hashKey, out targetOff))
                            {
                                int p512 = (int)((MAP_ALIGN - (appendPos % MAP_ALIGN)) % MAP_ALIGN);
                                if (p512 > 0)
                                {
                                    rFs.Seek(appendPos, SeekOrigin.Begin);
                                    rFs.Write(ZeroPad512, 0, p512);
                                    appendPos += p512;
                                }
                                targetOff = (uint)appendPos;
                                mapDedup[hashKey] = targetOff;
                                rFs.Seek(appendPos, SeekOrigin.Begin);
                                rFs.Write(ioBuf, 0, sz);
                                appendPos += sz;
                            }

                            WriteUInt32LE(rFs, job.RemPermOff + 0x44, job.SampleSz);
                            WriteUInt32LE(rFs, job.RemPermOff + 0x48, 0u);
                            WriteUInt32LE(rFs, job.RemPermOff + 0x4C, targetOff);

                            if (job.RemMouthOff > 0 && job.RemMouthCap > 0 && job.DonorMouth != null && job.DonorMouth.Length > 0)
                            {
                                int wrLen = Math.Min(job.DonorMouth.Length, job.RemMouthCap);
                                WriteUInt32LE(rFs, job.RemPermOff + 0x60, (uint)wrLen);
                                rFs.Seek(job.RemMouthOff, SeekOrigin.Begin);
                                rFs.Write(job.DonorMouth, 0, wrLen);
                            }
                        }

                        int fPad = (int)((MAP_ALIGN - (appendPos % MAP_ALIGN)) % MAP_ALIGN);
                        if (fPad > 0)
                        {
                            rFs.Seek(appendPos, SeekOrigin.Begin);
                            rFs.Write(ZeroPad512, 0, fPad);
                            appendPos += fPad;
                        }
                        if (appendPos > MAX_MAP_SIZE)
                            throw new Exception("Map size exceeded 1GB safety cap: " + plan.MapName);
                        WriteUInt32LE(rFs, 8, (uint)appendPos);
                    }
                    else
                    {
                        Console.WriteLine("        (" + mapNum + "/" + workPlans.Count + ") " + plan.MapName + " (" + shownTexCount + " tekstur)...");
                    }
                }
            }
        }

        if (mode == "install_full")
        {
            Console.WriteLine("  [4/4] Zakonczono przenoszenie zasobow (tekst, napisy, " + encodedTexCache.Count + " tekstury, polski dubbing i synchronizacja ust).");
        }
        else
        {
            Console.WriteLine("  [4/4] Tryb kinowy - zakonczono przenoszenie zasobow (tekst, napisy, " + encodedTexCache.Count + " tekstury, pozostawiono angielski dubbing).");
        }
    }
}
"@

if (-not ("StubbsPlDonorPatcher" -as [type])) {
    Add-Type -TypeDefinition $csCode -Language CSharp -ReferencedAssemblies System.Web.Extensions, System.Drawing
}

[StubbsPlDonorPatcher]::Run($Mode, $GameDir, $DonorDir, $PatchDir)
