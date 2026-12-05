// Pence.exe: Pençe'nin başlatıcısı.
// Arayüz ve işleyiş uygulama\pence.ps1 dosyasındadır; bu program onu kendi süreci içinde,
// konsol penceresi açmadan çalıştırır. Böylece görev çubuğunda ve Görev Yöneticisi'nde "Pençe" görünür.
using System;
using System.Diagnostics;
using System.IO;
using System.Management.Automation;
using System.Management.Automation.Runspaces;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;

[assembly: AssemblyTitle("Pençe")]
[assembly: AssemblyProduct("Pençe")]
[assembly: AssemblyDescription("Linki yapıştır, videoyu kapsın")]
[assembly: AssemblyVersion("1.0.0.0")]
[assembly: AssemblyFileVersion("1.0.0.0")]

static class Pence
{
    [DllImport("shell32.dll", CharSet = CharSet.Unicode)]
    static extern int SetCurrentProcessExplicitAppUserModelID(string id);

    [DllImport("user32.dll")]
    static extern bool SetForegroundWindow(IntPtr pencere);

    [DllImport("user32.dll")]
    static extern bool ShowWindow(IntPtr pencere, int komut);

    [DllImport("user32.dll")]
    static extern bool IsIconic(IntPtr pencere);

    [STAThread]
    static int Main(string[] args)
    {
        bool ilk;
        // Kurulum programı da bu adı bilir: Pençe açıkken güncelleme ve kaldırma beklesin diye.
        using (var tekOrnek = new Mutex(true, "PenceTekOrnek", out ilk))
        {
            if (!ilk) { OneGetir(); return 0; }
            SetCurrentProcessExplicitAppUserModelID("Pence.Uygulama");
            // Yalnız bu süreç için geçerlidir; bilgisayarın ayarı değişmez.
            Environment.SetEnvironmentVariable("PSExecutionPolicyPreference", "RemoteSigned");
            try
            {
                string klasor = Path.GetDirectoryName(Assembly.GetExecutingAssembly().Location);
                string betik = Path.Combine(klasor, "uygulama", "pence.ps1");
                if (!File.Exists(betik)) throw new FileNotFoundException("Program dosyaları eksik. Pençe'yi yeniden kur.\n\n" + betik);

                using (var alan = RunspaceFactory.CreateRunspace())
                {
                    alan.ApartmentState = ApartmentState.STA;
                    alan.ThreadOptions = PSThreadOptions.UseCurrentThread;
                    alan.Open();
                    using (var ps = PowerShell.Create())
                    {
                        ps.Runspace = alan;
                        ps.AddCommand(betik);
                        if (args.Length > 0) ps.AddParameter("Url", args[0]);
                        ps.Invoke();
                    }
                }
                return 0;
            }
            catch (Exception hata)
            {
                MessageBox.Show("Pençe açılamadı.\n\n" + hata.Message, "Pençe", MessageBoxButtons.OK, MessageBoxIcon.Error);
                return 1;
            }
        }
    }

    static void OneGetir()
    {
        var ben = Process.GetCurrentProcess();
        foreach (var p in Process.GetProcessesByName(ben.ProcessName))
        {
            if (p.Id == ben.Id || p.MainWindowHandle == IntPtr.Zero) continue;
            if (IsIconic(p.MainWindowHandle)) ShowWindow(p.MainWindowHandle, 9);
            SetForegroundWindow(p.MainWindowHandle);
            return;
        }
    }
}
