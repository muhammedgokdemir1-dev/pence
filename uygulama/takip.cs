// Taşınan ya da adı değiştirilen videoları bulur.
// NTFS diskte her dosyanın taşınınca değişmeyen bir kimlik numarası vardır; Pençe bunu saklar
// ve dosya aynı disk içinde nereye giderse gitsin klasör taramadan yeni yolunu öğrenir.
using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using Microsoft.Win32.SafeHandles;

public static class PenceTakip
{
    [StructLayout(LayoutKind.Sequential)]
    struct Bilgi
    {
        public uint Ozellik;
        public uint Olusturma1, Olusturma2, Erisim1, Erisim2, Yazma1, Yazma2;
        public uint DiskNo, BoyUst, BoyAlt, Baglanti, SiraUst, SiraAlt;
    }

    [StructLayout(LayoutKind.Explicit, Size = 24)]
    struct Tanim
    {
        [FieldOffset(0)] public uint Boy;
        [FieldOffset(4)] public int Tur;
        [FieldOffset(8)] public long Kimlik;
    }

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern SafeFileHandle CreateFileW(string ad, uint erisim, uint paylasim, IntPtr guvenlik, uint acilis, uint bayrak, IntPtr sablon);

    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool GetFileInformationByHandle(SafeFileHandle h, out Bilgi bilgi);

    [DllImport("kernel32.dll", SetLastError = true)]
    static extern SafeFileHandle OpenFileById(SafeFileHandle ipucu, ref Tanim tanim, uint erisim, uint paylasim, IntPtr guvenlik, uint bayrak);

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern uint GetFinalPathNameByHandleW(SafeFileHandle h, StringBuilder yol, uint boy, uint bayrak);

    const uint Paylas = 7, Mevcut = 3, KlasorAcabil = 0x02000000, OzellikOku = 0x80;

    static bool Oku(string yol, out Bilgi b)
    {
        b = new Bilgi();
        using (var h = CreateFileW(yol, 0, Paylas, IntPtr.Zero, Mevcut, KlasorAcabil, IntPtr.Zero))
            return !h.IsInvalid && GetFileInformationByHandle(h, out b);
    }

    // "diskNo:dosyaNo" biçiminde kimlik; alınamazsa null.
    public static string Kimlik(string yol)
    {
        Bilgi b;
        if (!Oku(yol, out b)) return null;
        ulong no = ((ulong)b.SiraUst << 32) | b.SiraAlt;
        return no == 0 ? null : b.DiskNo + ":" + no;
    }

    // Kimliğin şu anki yolu; dosya silinmişse ya da disk takılı değilse null.
    public static string Bul(string kimlik)
    {
        var p = (kimlik ?? "").Split(':');
        uint disk; ulong no;
        if (p.Length != 2 || !uint.TryParse(p[0], out disk) || !ulong.TryParse(p[1], out no)) return null;
        foreach (var s in DriveInfo.GetDrives())
        {
            try
            {
                if (s.DriveType == DriveType.Network || !s.IsReady) continue;
                string kok = s.RootDirectory.FullName;
                Bilgi b;
                if (!Oku(kok, out b) || b.DiskNo != disk) continue;
                using (var ipucu = CreateFileW(kok, 0, Paylas, IntPtr.Zero, Mevcut, KlasorAcabil, IntPtr.Zero))
                {
                    var t = new Tanim { Boy = 24, Tur = 0, Kimlik = unchecked((long)no) };
                    using (var h = OpenFileById(ipucu, ref t, OzellikOku, Paylas, IntPtr.Zero, KlasorAcabil))
                    {
                        if (h.IsInvalid) return null;
                        var y = new StringBuilder(32768);
                        uint n = GetFinalPathNameByHandleW(h, y, (uint)y.Capacity, 0);
                        if (n == 0 || n >= y.Capacity) return null;
                        string yol = y.ToString();
                        return yol.StartsWith(@"\\?\") ? yol.Substring(4) : yol;
                    }
                }
            }
            catch (Exception) { }
        }
        return null;
    }
}
