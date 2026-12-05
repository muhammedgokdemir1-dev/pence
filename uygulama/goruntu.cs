// Pençe oynatıcısının görüntü katmanı.
// ffmpeg videonun karelerini çözer ve buraya ham piksel olarak yollar; kareler ekrana burada basılır.
// Ses WPF'nin MediaElement'inden gelir ve saat olarak kullanılır; ses yoksa kronometre saat olur.
// Böylece Windows'un eski video altyapısı (Windows Media Player) çalışmasa da görüntü gelir.
using System;
using System.Collections.Concurrent;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Threading;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Imaging;

public class PenceGoruntu
{
    class Kare { public double Zaman; public byte[] Veri; }

    const double Fps = 30.0;
    readonly string ffmpeg;
    readonly MediaElement medya;
    readonly ConcurrentBag<byte[]> havuz = new ConcurrentBag<byte[]>();
    readonly Stopwatch kronometre = new Stopwatch();
    string dosya;
    int genislik, yukseklik, boy;
    Process islem;
    BlockingCollection<Kare> kuyruk;
    CancellationTokenSource iptal;
    Kare bekleyen;
    bool bagli, ilkKare;
    double kronoTaban;

    public WriteableBitmap Bitmap { get; private set; }
    public bool MedyaSaati { get; set; }
    public double Hiz { get; private set; }
    public int CizilenKare { get; private set; }
    public bool Bitti { get; private set; }

    public PenceGoruntu(string ffmpeg, MediaElement medya)
    {
        this.ffmpeg = ffmpeg;
        this.medya = medya;
        Hiz = 1.0;
        MedyaSaati = true;
    }

    public double Saat
    {
        get
        {
            if (MedyaSaati) return medya.Position.TotalSeconds;
            return kronoTaban + kronometre.Elapsed.TotalSeconds * Hiz;
        }
    }

    public WriteableBitmap Ac(string dosya, int genislik, int yukseklik, double baslangic)
    {
        Durdur();
        byte[] eski;
        while (havuz.TryTake(out eski)) { }
        this.dosya = dosya;
        this.genislik = genislik;
        this.yukseklik = yukseklik;
        boy = genislik * yukseklik * 4;
        Bitmap = new WriteableBitmap(genislik, yukseklik, 96, 96, PixelFormats.Bgra32, null);
        CizilenKare = 0;
        kronometre.Reset();
        kronoTaban = baslangic;
        Baslat(baslangic);
        if (!bagli) { CompositionTarget.Rendering += Ciz; bagli = true; }
        return Bitmap;
    }

    public void KronoBaslat() { if (!MedyaSaati) kronometre.Start(); }

    public void KronoDurdur()
    {
        double s = Saat;
        kronometre.Reset();
        kronoTaban = s;
    }

    public void HizAyarla(double hiz)
    {
        double s = Saat;
        bool calisiyor = kronometre.IsRunning;
        kronometre.Reset();
        kronoTaban = s;
        Hiz = hiz;
        if (calisiyor) kronometre.Start();
    }

    public void Sar(double zaman)
    {
        bool calisiyor = kronometre.IsRunning;
        kronometre.Reset();
        kronoTaban = zaman;
        if (calisiyor) kronometre.Start();
        Baslat(zaman);
    }

    public void Kapat()
    {
        Durdur();
        if (bagli) { CompositionTarget.Rendering -= Ciz; bagli = false; }
        kronometre.Reset();
        Bitmap = null;
        byte[] eski;
        while (havuz.TryTake(out eski)) { }
    }

    void Baslat(double zaman)
    {
        Durdur();
        Bitti = false;
        ilkKare = true;
        var k = new BlockingCollection<Kare>(new ConcurrentQueue<Kare>(), 6);
        var ip = new CancellationTokenSource();
        kuyruk = k;
        iptal = ip;

        var bilgi = new ProcessStartInfo(ffmpeg);
        bilgi.Arguments = string.Format(CultureInfo.InvariantCulture,
            "-nostdin -hide_banner -loglevel error -protocol_whitelist file -ss {0:0.###} -i \"{1}\" -an -sn -dn " +
            "-vf \"fps={2},scale={3}:{4}:flags=bilinear\" -pix_fmt bgra -f rawvideo pipe:1",
            Math.Max(0, zaman), dosya, Fps, genislik, yukseklik);
        bilgi.UseShellExecute = false;
        bilgi.CreateNoWindow = true;
        bilgi.RedirectStandardOutput = true;
        bilgi.RedirectStandardError = true;
        Process p;
        try { p = Process.Start(bilgi); }
        catch (Exception) { k.CompleteAdding(); return; }
        p.ErrorDataReceived += delegate { };
        p.BeginErrorReadLine();
        islem = p;

        Stream akis = p.StandardOutput.BaseStream;
        int b = boy;
        double bas = zaman;
        var okuyucu = new Thread(delegate ()
        {
            int i = 0;
            try
            {
                while (!ip.IsCancellationRequested)
                {
                    byte[] veri;
                    if (!havuz.TryTake(out veri) || veri.Length != b) veri = new byte[b];
                    int dolu = 0;
                    while (dolu < b)
                    {
                        int n = akis.Read(veri, dolu, b - dolu);
                        if (n <= 0) break;
                        dolu += n;
                    }
                    if (dolu < b) break;
                    k.Add(new Kare { Zaman = bas + i / Fps, Veri = veri }, ip.Token);
                    i++;
                }
            }
            catch (Exception) { }
            finally { try { k.CompleteAdding(); } catch (Exception) { } }
        });
        okuyucu.IsBackground = true;
        okuyucu.Start();
    }

    void Durdur()
    {
        if (iptal != null) { iptal.Cancel(); iptal = null; }
        if (islem != null)
        {
            try { if (!islem.HasExited) islem.Kill(); } catch (Exception) { }
            islem.Dispose();
            islem = null;
        }
        if (kuyruk != null)
        {
            Kare x;
            while (kuyruk.TryTake(out x)) havuz.Add(x.Veri);
            kuyruk = null;
        }
        if (bekleyen != null) { havuz.Add(bekleyen.Veri); bekleyen = null; }
    }

    // Her ekran yenilemesinde: saati geçmiş en son kareyi bas, aradakileri atla.
    void Ciz(object s, EventArgs e)
    {
        var k = kuyruk;
        if (k == null || Bitmap == null) return;
        double saat = Saat;
        Kare son = null;
        while (true)
        {
            if (bekleyen == null)
            {
                Kare x;
                if (!k.TryTake(out x)) break;
                bekleyen = x;
            }
            if (ilkKare || bekleyen.Zaman <= saat + 0.015)
            {
                if (son != null) havuz.Add(son.Veri);
                son = bekleyen;
                bekleyen = null;
                if (ilkKare) { ilkKare = false; break; }
            }
            else break;
        }
        if (son != null)
        {
            Bitmap.WritePixels(new Int32Rect(0, 0, genislik, yukseklik), son.Veri, genislik * 4, 0);
            havuz.Add(son.Veri);
            CizilenKare++;
        }
        if (k.IsCompleted && bekleyen == null) Bitti = true;
    }
}
