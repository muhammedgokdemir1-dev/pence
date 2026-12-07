<p align="center"><img src="uygulama/pence.png" width="96" alt="Pençe simgesi"></p>

<h1 align="center">Pençe</h1>

<p align="center"><b>Linki yapıştır, videoyu kapsın.</b><br>Windows için video indirme paneli, kitaplığı ve oynatıcısı.</p>

![Pençe paneli (örnek videolarla)](gorseller/panel.jpg)

> **Yalnızca Windows 10 (1809 ve sonrası) ve Windows 11, 64 bit.** Mac ve Linux'ta çalışmaz.

## Kurulum

1. [Son sürüm sayfasından](https://github.com/muhammedgokdemir1-dev/pence/releases/latest) **`Pence-Kurulum-...exe`** dosyasını indir ve çalıştır.
2. Windows "Windows kişisel bilgisayarınızı korudu" derse: **Ek bilgi → Yine de çalıştır**. Kurulum dosyası dijital olarak imzalı değildir; istemiyorsan [kaynaktan kendin derleyebilirsin](#kaynaktan-derleme).
3. **Gerekli programlar** sayfasında eksik olan varsa **Eksikleri indir ve kur** düğmesine bas. Üçü de kurulmadan kurulum ilerlemez:

| Program | Ne için |
|---|---|
| [yt-dlp](https://github.com/yt-dlp/yt-dlp) | videoyu indirir |
| [FFmpeg](https://ffmpeg.org) | görüntü ve sesi birleştirir, küçük resim ve oynatma |
| [Deno](https://deno.com) | yt-dlp'nin YouTube için kullandığı çalıştırıcı |

Bunlar Windows'un kendi program yükleyicisi **winget** ile kurulur. winget yoksa Microsoft Store'dan "Uygulama Yükleyicisi" kurulmalıdır.

Kurulum yönetici izni istemez ve yalnız senin kullanıcı hesabına kurulur.

> **Akıllı Uygulama Denetimi** (Smart App Control) açık olan bilgisayarlarda imzasız programlar engellenir; Pençe bu bilgisayarlarda büyük olasılıkla çalışmaz. Bunun için güvenlik ayarını kapatmanı önermiyoruz.

## Neler yapar

- Linki yapıştır (pencerede herhangi bir yerde `Ctrl+V`) ya da sürükleyip bırak, biçimi seç, **Pençele**'ye bas.
- Birden çok link sırayla iner. Biçim: en iyi kalite, 720p ya da yalnız ses (MP3).
- Videolar Windows'un **İndirilenler** klasörüne iner.
- Kitaplık: küçük resimler, arama, sıralama, favoriler, "Devam et" ve "İzlenmemiş" süzgeçleri.
- Panelin içinde oynatıcı: kaldığın yerden devam, sıradakine geçiş, 0,5x - 2x arası hız menüsü.
- Pençe ile inen bir videoyu başka klasöre taşısan ya da adını değiştirsen de kitaplıkta kalır (aynı diskte her yerde; başka diske taşınırsa Masaüstü, Belgeler, Videolar, Resimler ve Müzik klasörlerinde adıyla bulunur).
- Sil, dosyayı Geri Dönüşüm Kutusu'na taşır.

### Oynatıcı kısayolları

| Tuş | İş |
|---|---|
| `Boşluk` / `K` | oynat, durdur |
| `←` `→` / `J` `L` | 5 / 10 saniye sar |
| `↑` `↓` / `M` | ses / sessiz |
| `N` / `P` | sonraki / önceki video |
| `F` / `F11` | tam ekran |
| `Esc` | kapat |

## Sorun giderme

- **Bir site indirmiyorsa:** siteler sık değişir. Paneldeki "İndiriciyi güncelle" düğmesine bas ya da `winget upgrade --id yt-dlp.yt-dlp --exact` komutunu çalıştır.
- **Giriş isteyen videolar** (gizli hesap, yaş sınırı) inmez; Pençe şifre ya da tarayıcı çerezi kullanmaz.
- Günlük dosyası: `%LOCALAPPDATA%\Pence\veri\son-indirme.log`

## Gizlilik

Pençe hiçbir veri toplamaz ve hesap istemez. Geçmiş, favoriler ve küçük resimler yalnız senin bilgisayarında, `%LOCALAPPDATA%\Pence` klasöründe durur. İnternete yalnız verdiğin linkler için yt-dlp (ve eksik program kurarken winget) bağlanır.

## Kaynaktan derleme

```powershell
winget install JRSoftware.InnoSetup
```

```powershell
powershell -NoProfile -ExecutionPolicy RemoteSigned -File .\derle.ps1
```

ZIP olarak indirdiysen Windows dosyaları engelleyebilir; `git clone` ile almak daha kolaydır. Çıktılar `cikti\` klasörüne yazılır.

| Klasör | İçerik |
|---|---|
| `uygulama/` | panel (PowerShell + WPF), oynatıcının görüntü katmanı, simge |
| `kaynak/` | `Pence.exe` başlatıcısı (C#) |
| `kurulum/` | Inno Setup betiği |
| `araclar/` | simgeyi yeniden üreten betik |

## Sorumluluk

Yalnızca indirme hakkın olan videoları indir (kendi içeriklerin, açık lisanslı ya da izin verilmiş içerikler). Sitelerin kullanım koşulları indirmeyi yasaklayabilir; sorumluluk kullanıcıdadır. Pençe hiçbir video sitesiyle bağlantılı değildir.

## Lisans

[MIT](LICENSE). yt-dlp, FFmpeg ve Deno ayrı programlardır, kendi lisanslarına tabidir ve bu depoda dağıtılmaz.
