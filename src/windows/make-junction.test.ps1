# For the tests in dead_mount.rs: makes a mount point to any target. `mklink /J` refuses a volume that is gone.
param([string]$Link, [string]$Target)
$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using Microsoft.Win32.SafeHandles;

public static class Junction
{
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern SafeFileHandle CreateFileW(string name, uint access, uint share, IntPtr security, uint creation,
        uint flags, IntPtr template);

    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool DeviceIoControl(SafeFileHandle file, uint code, byte[] input, int inputSize, IntPtr output,
        int outputSize, out int returned, IntPtr overlapped);

    // REPARSE_DATA_BUFFER of a mount point: the name Windows follows, then an empty name for display.
    public static byte[] Buffer(string target)
    {
        string path = target.StartsWith(@"\\?\") ? target.Substring(4) : target;
        byte[] name = Encoding.Unicode.GetBytes(@"\??\" + path);
        MemoryStream buffer = new MemoryStream();
        BinaryWriter writer = new BinaryWriter(buffer);
        writer.Write(0xA0000003u);
        writer.Write((ushort)(8 + name.Length + 4));
        writer.Write((ushort)0);
        writer.Write((ushort)0);
        writer.Write((ushort)name.Length);
        writer.Write((ushort)(name.Length + 2));
        writer.Write((ushort)0);
        writer.Write(name);
        writer.Write(0);
        writer.Flush();
        return buffer.ToArray();
    }

    public static void Make(string link, string target)
    {
        Directory.CreateDirectory(link);
        // GENERIC_WRITE, OPEN_EXISTING, FILE_FLAG_BACKUP_SEMANTICS and FILE_FLAG_OPEN_REPARSE_POINT
        using (SafeFileHandle folder = CreateFileW(link, 0x40000000, 0, IntPtr.Zero, 3, 0x02200000, IntPtr.Zero))
        {
            if (folder.IsInvalid) throw new Win32Exception();
            byte[] buffer = Buffer(target);
            int returned;
            // FSCTL_SET_REPARSE_POINT
            if (!DeviceIoControl(folder, 0x000900A4, buffer, buffer.Length, IntPtr.Zero, 0, out returned, IntPtr.Zero))
                throw new Win32Exception();
        }
    }
}
'@
[Junction]::Make($Link, $Target)
