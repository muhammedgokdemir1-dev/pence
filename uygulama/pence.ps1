# Pençe: linki yapıştır, video İndirilenler klasörüne insin, kitaplıkta izle.
# İndirme işini yt-dlp, küçük resimleri ffmpeg yapar. Görünüm .xaml dosyalarındadır.
param(
    [string]$Url,     # verilirse pencere açılır açılmaz sıraya eklenir
    [string]$Hedef    # boşsa Windows'un İndirilenler klasörü
)

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, Microsoft.VisualBasic

if (-not $Hedef) { $Hedef = $env:PENCE_HEDEF }
if (-not $Hedef) {
    try { $Hedef = (New-Object -ComObject Shell.Application).NameSpace('shell:Downloads').Self.Path } catch {}
    if (-not $Hedef) { $Hedef = Join-Path $env:USERPROFILE 'Downloads' }
}

# Kurulumdan hemen sonra açık süreçlerin PATH'i eskidir; güncelini kayıt defterinden al.
$env:Path = (@(
    [Environment]::GetEnvironmentVariable('Path', 'Machine'),
    [Environment]::GetEnvironmentVariable('Path', 'User'),
    (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Links'),
    $env:Path) | Where-Object { $_ }) -join ';'

function Program-Bul($ad) {
    # winget sürümü öncelikli: pip ile kurulan yt-dlp.exe'yi Akıllı Uygulama Denetimi engelleyebiliyor.
    $yol = Join-Path $env:LOCALAPPDATA "Microsoft\WinGet\Links\$ad.exe"
    if (Test-Path -LiteralPath $yol) { return $yol }
    (Get-Command "$ad.exe" -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
}

# Pençe bu programlar olmadan çalışmaz. Kurulum sihirbazı bunları şart koşar; sonradan silinirse burada yakalanır.
function Eksik-Programlar {
    $eksik = @()
    if (-not (Program-Bul 'yt-dlp')) { $eksik += 'yt-dlp.yt-dlp' }
    $f = Program-Bul 'ffmpeg'
    if (-not $f -or -not (Test-Path -LiteralPath (Join-Path (Split-Path $f) 'ffprobe.exe'))) { if (-not (Program-Bul 'ffprobe')) { $eksik += 'Gyan.FFmpeg' } }
    if (-not (Program-Bul 'deno')) { $eksik += 'DenoLand.Deno' }
    $eksik
}

$eksik = @(Eksik-Programlar)
if ($eksik.Count) {
    $soru = "Pençe'nin çalışması için şu programlar gerekli ama bulunamadı:`n`n$($eksik -join "`n")`n`nŞimdi indirilip kurulsun mu? (Windows'un winget aracı kullanılır.)"
    if ([Windows.MessageBox]::Show($soru, 'Pençe', 'YesNo', 'Warning') -eq 'Yes') {
        try {
            foreach ($paket in $eksik) {
                Start-Process cmd.exe "/c winget install --id $paket --exact --source winget || pause" -Wait
            }
        } catch {}
        $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User') + ';' + $env:Path
        $eksik = @(Eksik-Programlar)
    }
    if ($eksik.Count) {
        [void][Windows.MessageBox]::Show("Gerekli programlar kurulmadan Pençe açılamaz:`n`n$($eksik -join "`n")", 'Pençe', 'OK', 'Error')
        return
    }
}
$ytdlp = Program-Bul 'yt-dlp'
$ffmpeg = Program-Bul 'ffmpeg'

# Kişisel veri programın yanında değil, kullanıcının kendi klasöründe durur; güncelleme onu silmez.
$veriKlasoru = if ($env:PENCE_VERI) { $env:PENCE_VERI } else { Join-Path $env:LOCALAPPDATA 'Pence\veri' }
$onbellek = Join-Path $veriKlasoru 'onbellek'
New-Item -ItemType Directory -Force -Path $onbellek | Out-Null
$veriDosyasi = Join-Path $veriKlasoru 'veri.json'
$gunluk = Join-Path $veriKlasoru 'son-indirme.log'

$videoTurleri = '.mp4', '.mkv', '.webm', '.mov', '.avi', '.m4v'
$sesTurleri = '.mp3', '.m4a', '.opus', '.ogg', '.wav', '.flac'
$tr = [Globalization.CultureInfo]::GetCultureInfo('tr-TR')
$inv = [Globalization.CultureInfo]::InvariantCulture
function Simge([int]$kod) { [string][char]$kod }
function Firca([string]$renk) { (New-Object Windows.Media.BrushConverter).ConvertFromString($renk) }

# --- Durum -----------------------------------------------------------------
$script:veri = @{
    gecmis = @{}; favoriler = @{}; konumlar = @{}; izlenenler = @{}; kimlikler = @{}; arandi = @{}
    ayarlar = @{ bicim = 'en-iyi'; ses = 0.8; siralama = 'yeni' }
}
$script:sira = @()
$script:aktif = $null
$script:islem = $null
$script:okuyucular = @()
$script:imza = $null
$script:kuyruk = New-Object System.Collections.Queue
$script:resimIsi = $null
$script:resimsizler = @{}
$script:filtre = 'tumu'
$script:panoGoruldu = @{}
$script:calan = $null
$script:sureSn = 0
$script:oynuyor = $false
$script:surukle = $false
$script:hiz = 1.0
$script:kontrolAcik = $true
$script:sonHareket = Get-Date
$script:sonFare = $null
$script:siraAdlari = @{ yeni = 'En yeni'; eski = 'En eski'; buyuk = 'En büyük'; ad = 'Ada göre' }
$script:siraDongusu = 'yeni', 'eski', 'buyuk', 'ad'

function Tablo($o) {
    $h = @{}
    if ($o) { foreach ($p in $o.PSObject.Properties) { $h[$p.Name] = $p.Value } }
    $h
}

function Veri-Oku {
    if (Test-Path -LiteralPath $veriDosyasi) {
        try {
            $j = ConvertFrom-Json ([IO.File]::ReadAllText($veriDosyasi))
            foreach ($k in 'gecmis', 'favoriler', 'konumlar', 'izlenenler', 'kimlikler', 'arandi') { $script:veri[$k] = Tablo $j.$k }
            $a = Tablo $j.ayarlar
            foreach ($k in @($a.Keys)) { $script:veri.ayarlar[$k] = $a[$k] }
        } catch {}
        return
    }
}

function Veri-Yaz {
    try {
        $gecici = "$veriDosyasi.tmp"
        [IO.File]::WriteAllText($gecici, (ConvertTo-Json -InputObject $script:veri -Depth 5), (New-Object Text.UTF8Encoding $false))
        if (Test-Path -LiteralPath $veriDosyasi) { [IO.File]::Replace($gecici, $veriDosyasi, [NullString]::Value) }
        else { [IO.File]::Move($gecici, $veriDosyasi) }
    } catch {}
}

# --- Pencere ---------------------------------------------------------------
$pencere = [Windows.Markup.XamlReader]::Parse([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'arayuz.xaml')))
$kartXaml = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'kart.xaml'))
$satirXaml = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'sira.xaml'))

$ui = @{}
foreach ($ad in 'Logo', 'StatVideo', 'StatBoyut', 'StatHafta', 'Selam', 'Kutu', 'LinkIpucu', 'Indir',
    'BicimEnIyi', 'Bicim720', 'BicimSes', 'PanoBandi', 'PanoLink', 'PanoIndir', 'PanoKapat', 'SiraListesi',
    'Durum', 'Guncelle', 'Sayi', 'FiltreTumu', 'FiltreFavori', 'FiltreDevam', 'FiltreYeni', 'FiltrePence',
    'Sirala', 'Ara', 'AraIpucu', 'Klasor', 'Kaydirma', 'Liste', 'Bos', 'BosLogo', 'BosBaslik', 'BosMetin',
    'Oynatici', 'SesSimge', 'Kapak', 'Medya', 'Goruntu', 'TiklamaAlani', 'OynHata', 'OynHataDis', 'OynUst', 'OynAlt', 'OynBaslik',
    'OynBilgi', 'OynKapat', 'Gecen', 'Toplam', 'Zaman', 'Onceki', 'OynatDurdur', 'Sonraki', 'SesDugme',
    'SesCubugu', 'Hiz', 'HizMenu', 'HizListe', 'OynYildiz', 'OynKlasor', 'TamEkran', 'SurukleKatmani', 'Bildirim', 'BildirimMetin',
    'BildirimIzle', 'BildirimKapat') {
    $ui[$ad] = $pencere.FindName($ad)
}

$logoYolu = Join-Path $PSScriptRoot 'pence.png'
if (Test-Path -LiteralPath $logoYolu) {
    $logo = New-Object Windows.Media.Imaging.BitmapImage
    $logo.BeginInit(); $logo.CacheOption = 'OnLoad'; $logo.UriSource = New-Object Uri($logoYolu); $logo.EndInit()
    $ui.Logo.Source = $logo
    $ui.BosLogo.Source = $logo
    $pencere.Icon = $logo
}

$saat = (Get-Date).Hour
$selam = if ($saat -lt 5) { 'İyi geceler' } elseif ($saat -lt 12) { 'Günaydın' } elseif ($saat -lt 18) { 'İyi günler' } elseif ($saat -lt 23) { 'İyi akşamlar' } else { 'İyi geceler' }
$ui.Selam.Text = "$selam. Bugün ne kapıyoruz?"
$ui.Durum.Text = "Videolar şuraya iner: $Hedef"

# --- Yardımcılar -----------------------------------------------------------
function Boyut-Yaz([double]$b) {
    if ($b -ge 1GB) { return [string]::Format($tr, '{0:0.0} GB', $b / 1GB) }
    if ($b -ge 1MB) { return [string]::Format($tr, '{0:0.0} MB', $b / 1MB) }
    [string]::Format($tr, '{0:0} KB', [Math]::Max(1, $b / 1KB))
}

function Sure-Yaz([double]$sn) {
    $t = [TimeSpan]::FromSeconds([Math]::Max(0, [Math]::Floor($sn)))
    if ($t.TotalHours -ge 1) { return '{0}:{1:00}:{2:00}' -f [int][Math]::Floor($t.TotalHours), $t.Minutes, $t.Seconds }
    '{0}:{1:00}' -f $t.Minutes, $t.Seconds
}

function Sure-Coz([string]$metin) {
    $metin = $metin.Trim()
    if ($metin -match '^\d+(\.\d+)?$') { return [double]::Parse($metin, $inv) }
    if ($metin -match '^(?:(\d+):)?(\d+):(\d+)$') { return [int]('0' + $Matches[1]) * 3600 + [int]$Matches[2] * 60 + [int]$Matches[3] }
    0
}

function Platform([string]$link) {
    if (-not $link) { return '' }
    try { $h = ([Uri]$link).Host.ToLowerInvariant() -replace '^(www|m|mobile)\.', '' } catch { return '' }
    $adlar = @{ 'instagram.com' = 'Instagram'; 'youtube.com' = 'YouTube'; 'youtu.be' = 'YouTube'; 'tiktok.com' = 'TikTok'
                'x.com' = 'X'; 'twitter.com' = 'X'; 'facebook.com' = 'Facebook'; 'fb.watch' = 'Facebook'; 'vimeo.com' = 'Vimeo'
                'reddit.com' = 'Reddit'; 'twitch.tv' = 'Twitch'; 'dailymotion.com' = 'Dailymotion'; 'soundcloud.com' = 'SoundCloud' }
    foreach ($k in $adlar.Keys) { if ($h -eq $k -or $h.EndsWith(".$k")) { return $adlar[$k] } }
    $h
}

function Bicim-Adi([string]$b) {
    switch ($b) { '720' { 'Video, 720p' } 'ses' { 'Yalnız ses, MP3' } default { 'Video, en iyi kalite' } }
}

function Dosya-Uri([string]$yol) {
    # '#' ve '%' içeren adlar için her parça ayrı kaçırılır.
    $parcalar = $yol.Split('\')
    $kacik = @($parcalar[0]) + @($parcalar | Select-Object -Skip 1 | ForEach-Object { [Uri]::EscapeDataString($_) })
    New-Object Uri('file:///' + ($kacik -join '/'))
}

function Resim-Yukle([string]$kaynak, [int]$genislik) {
    try {
        $r = New-Object Windows.Media.Imaging.BitmapImage
        $r.BeginInit()
        if ($kaynak -notmatch '^https?://') { $r.CacheOption = 'OnLoad' }
        if ($genislik) { $r.DecodePixelWidth = $genislik }
        $r.UriSource = New-Object Uri($kaynak)
        $r.EndInit()
        $r
    } catch { $null }
}

# --- Kitaplık --------------------------------------------------------------
# --- Taşınan videolar ------------------------------------------------------
# Pençe ile inen bir video başka klasöre taşınırsa kitaplıkta kalsın diye kaydı yeni yoluna aktarılır.
$takipVar = $false
try {
    if (-not ('PenceTakip' -as [type])) { Add-Type -TypeDefinition ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'takip.cs'))) }
    $takipVar = $true
} catch { Add-Content -LiteralPath $gunluk -Value "DOSYA TAKİBİ KURULAMADI: $($_.Exception.Message)" -Encoding UTF8 -ErrorAction SilentlyContinue }
function Kayit-Tasi([string]$eski, [string]$yeni) {
    foreach ($k in 'gecmis', 'favoriler', 'konumlar', 'izlenenler', 'kimlikler') {
        if ($script:veri[$k].ContainsKey($eski)) {
            $deger = $script:veri[$k][$eski]
            $script:veri[$k].Remove($eski)
            $script:veri[$k][$yeni] = $deger
        }
    }
}

function Uygun-Yer([string]$yol) {
    $yol -and $yol -notmatch '\\\$Recycle\.Bin\\' -and (($videoTurleri + $sesTurleri) -contains [IO.Path]::GetExtension($yol).ToLowerInvariant()) -and (Test-Path -LiteralPath $yol -PathType Leaf)
}

function Tasinanlari-Bul {
    $degisti = $false
    $kayip = @{}    # dosya adı -> eski yol
    foreach ($yol in @($script:veri.gecmis.Keys)) {
        if (Test-Path -LiteralPath $yol) {
            if ($script:veri.arandi[$yol]) { $script:veri.arandi.Remove($yol); $degisti = $true }
            if ($takipVar -and -not $script:veri.kimlikler[$yol]) {
                $no = [PenceTakip]::Kimlik($yol)
                if ($no) { $script:veri.kimlikler[$yol] = $no; $degisti = $true }
            }
            continue
        }
        $yeni = if ($takipVar -and $script:veri.kimlikler[$yol]) { [PenceTakip]::Bul([string]$script:veri.kimlikler[$yol]) }
        if ((Uygun-Yer $yeni) -and -not $script:veri.gecmis.ContainsKey($yeni)) { Kayit-Tasi $yol $yeni; $degisti = $true }
        elseif (-not $script:veri.arandi[$yol]) { $kayip[(Split-Path -Leaf $yol)] = $yol; $script:veri.arandi[$yol] = $true; $degisti = $true }
    }
    if ($kayip.Count) {
        # Kimlikle bulunamayanlar (eski kayıtlar, başka diske taşınanlar) bilinen klasörlerde adıyla aranır.
        $kokler = @($Hedef) + @('Desktop', 'MyVideos', 'MyDocuments', 'MyPictures', 'MyMusic' | ForEach-Object { [Environment]::GetFolderPath($_) })
        foreach ($kok in ($kokler | Where-Object { $_ } | Select-Object -Unique)) {
            if (-not $kayip.Count) { break }
            Get-ChildItem -LiteralPath $kok -File -Recurse -Depth 4 -ErrorAction SilentlyContinue | ForEach-Object {
                $eski = $kayip[$_.Name]
                if ($eski -and -not $script:veri.gecmis.ContainsKey($_.FullName)) {
                    Kayit-Tasi $eski $_.FullName
                    $script:veri.arandi.Remove($_.FullName)
                    $kayip.Remove($_.Name)
                    if ($takipVar) { $script:veri.kimlikler[$_.FullName] = [PenceTakip]::Kimlik($_.FullName) }
                    $degisti = $true
                }
            }
        }
    }
    if ($degisti) { Veri-Yaz }
}

function Videolari-Bul {
    $gorulen = @{}
    Get-ChildItem -LiteralPath $Hedef -File -ErrorAction SilentlyContinue | Where-Object {
        $uz = $_.Extension.ToLowerInvariant()
        $_.Name -notmatch '\.(f[\w-]*\d[\w-]*|temp)\.\w+$' -and    # yt-dlp'nin yarım parçaları
        (($videoTurleri -contains $uz) -or (($sesTurleri -contains $uz) -and $script:veri.gecmis.ContainsKey($_.FullName)))
    } | ForEach-Object { $gorulen[$_.FullName] = $true; $_ }
    # Pençe ile inip başka klasöre taşınanlar
    foreach ($yol in @($script:veri.gecmis.Keys)) {
        if (-not $gorulen[$yol] -and (Test-Path -LiteralPath $yol -PathType Leaf)) { Get-Item -LiteralPath $yol -Force -ErrorAction SilentlyContinue }
    }
}

function Anahtar($dosya) {
    $md5 = [Security.Cryptography.MD5]::Create()
    $bayt = [Text.Encoding]::UTF8.GetBytes("$($dosya.FullName)|$($dosya.Length)|$($dosya.LastWriteTimeUtc.Ticks)")
    ([BitConverter]::ToString($md5.ComputeHash($bayt))) -replace '-', ''
}

function Resim-Koy($kart) {
    $a = $kart.Tag.Anahtar
    $sureDosyasi = Join-Path $onbellek "$a.txt"
    if (Test-Path -LiteralPath $sureDosyasi) {
        $sn = Sure-Coz ([IO.File]::ReadAllText($sureDosyasi))
        if ($sn -ge 1) {
            $kart.Tag.SureSn = $sn
            $kart.FindName('Sure').Text = Sure-Yaz $sn
            $kart.FindName('SureKutu').Visibility = 'Visible'
        }
    }
    $jpg = Join-Path $onbellek "$a.jpg"
    if (-not (Test-Path -LiteralPath $jpg)) { return $false }
    $r = Resim-Yukle $jpg 0
    if (-not $r) { return $false }
    $kart.FindName('Resim').Source = $r
    $kart.FindName('Yedek').Visibility = 'Collapsed'
    $true
}

function Kart-Yap($dosya) {
    $kart = [Windows.Markup.XamlReader]::Parse($kartXaml)
    $yol = $dosya.FullName
    $link = $script:veri.gecmis[$yol]
    $ses = $sesTurleri -contains $dosya.Extension.ToLowerInvariant()
    $baslik = $dosya.BaseName -replace ' \[[^\[\]]+\]$', ''
    $kart.Tag = [pscustomobject]@{
        Yol = $yol; Ad = $dosya.Name; Baslik = $baslik; Tarih = $dosya.LastWriteTime; Boyut = $dosya.Length
        Aractan = [bool]$link; Link = $link; Anahtar = (Anahtar $dosya); Ses = $ses; SureSn = 0.0
    }

    $bilgi = "$(Boyut-Yaz $dosya.Length)  ·  $($dosya.LastWriteTime.ToString('d MMM yyyy', $tr))"
    if ($link) { $bilgi += "  ·  $(Platform $link)" }
    if ($ses) { $bilgi += '  ·  ses'; $kart.FindName('Yedek').Text = Simge 0xE8D6 }
    if ($dosya.DirectoryName.TrimEnd('\') -ne $Hedef.TrimEnd('\')) { $bilgi += "  ·  📁 $($dosya.Directory.Name)"; $kart.FindName('Bilgi').ToolTip = $dosya.DirectoryName }
    $kart.FindName('Baslik').Text = $baslik
    $kart.FindName('Bilgi').Text = $bilgi

    $oynat = $kart.FindName('Oynat')
    $oynat.ToolTip = $dosya.Name
    [Windows.Automation.AutomationProperties]::SetName($oynat, "Oynat: $baslik")
    foreach ($ad in 'Oynat', 'Goster', 'Sil', 'Yildiz') { $kart.FindName($ad).Tag = $yol }
    $oynat.add_Click({ param($d) Oynat $d.Tag })
    $kart.FindName('Goster').add_Click({ param($d) Klasorde-Goster $d.Tag })
    $kart.FindName('Sil').add_Click({ param($d) Video-Sil $d.Tag })
    $kart.FindName('Yildiz').add_Click({ param($d) Favori-Degistir $d.Tag })
    $kopyala = $kart.FindName('Kopyala')
    if ($link) {
        $kopyala.Tag = $link
        $kopyala.add_Click({ param($d)
            try { [Windows.Clipboard]::SetText($d.Tag); $script:panoGoruldu[$d.Tag] = $true; Bildir 'Link panoya kopyalandı.' $null }
            catch { Bildir 'Pano şu an kullanılamıyor, tekrar dene.' $null }
        })
    } else { $kopyala.Visibility = 'Collapsed' }
    $kart
}

function Kart-Guncelle($kart) {
    $t = $kart.Tag
    $fav = [bool]$script:veri.favoriler[$t.Yol]
    $y = $kart.FindName('Yildiz')
    if ($fav) { $y.Content = Simge 0xE735; $y.Foreground = Firca '#FFB347'; $y.Opacity = 1 }
    else { $y.Content = Simge 0xE734; $y.Foreground = [Windows.Media.Brushes]::White; $y.ClearValue([Windows.UIElement]::OpacityProperty) }

    $kart.FindName('Rozet').Visibility = if ($t.Aractan -and -not $script:veri.izlenenler[$t.Yol]) { 'Visible' } else { 'Collapsed' }

    $konum = $script:veri.konumlar[$t.Yol]
    $ilerleme = $kart.FindName('Ilerleme')
    if ($konum -and $t.SureSn -gt 0) {
        $p = [Math]::Min(1.0, [Math]::Max(0.02, [double]$konum / $t.SureSn))
        $ilerleme.ColumnDefinitions[0].Width = New-Object Windows.GridLength($p, 'Star')
        $ilerleme.ColumnDefinitions[1].Width = New-Object Windows.GridLength((1 - $p), 'Star')
        $ilerleme.Visibility = 'Visible'
    } else { $ilerleme.Visibility = 'Collapsed' }
}

function Kart-Bul([string]$yol) {
    foreach ($k in $ui.Liste.Children) { if ($k.Tag.Yol -eq $yol) { return $k } }
    $null
}

# Kartlar satırı tam dolduracak genişliğe ayarlanır.
function Kartlari-Diz {
    $alan = $ui.Kaydirma.ViewportWidth - $ui.Liste.Margin.Left - $ui.Liste.Margin.Right - 4
    if ($alan -le 0) { return }
    $sutun = [Math]::Max(1, [Math]::Floor($alan / 300))
    $genislik = [Math]::Floor($alan / $sutun) - 16
    $ic = $genislik - 14
    $yukseklik = [Math]::Round($ic * 9 / 16)
    $kirp = New-Object Windows.Media.RectangleGeometry((New-Object Windows.Rect(0, 0, $ic, $yukseklik)), 11, 11)
    $kirp.Freeze()
    foreach ($kart in $ui.Liste.Children) {
        $kart.Width = $genislik
        $kapak = $kart.FindName('Kapak')
        $kapak.Height = $yukseklik
        $kapak.Clip = $kirp
    }
}

function Kartlari-Sirala {
    $mod = $script:veri.ayarlar.siralama
    $kartlar = @($ui.Liste.Children)
    if ($mod -eq 'eski') { $sirali = $kartlar | Sort-Object { $_.Tag.Tarih } }
    elseif ($mod -eq 'buyuk') { $sirali = $kartlar | Sort-Object { $_.Tag.Boyut } -Descending }
    elseif ($mod -eq 'ad') { $sirali = $kartlar | Sort-Object { $_.Tag.Baslik } }
    else { $sirali = $kartlar | Sort-Object { $_.Tag.Tarih } -Descending }
    $ui.Liste.Children.Clear()
    foreach ($k in $sirali) { [void]$ui.Liste.Children.Add($k) }
    $ui.Sirala.Content = "Sırala: $($script:siraAdlari[$mod])"
}

function Suz {
    $aranan = $ui.Ara.Text.Trim()
    $gorunen = 0
    foreach ($kart in $ui.Liste.Children) {
        $t = $kart.Tag
        $uyar = switch ($script:filtre) {
            'favori' { [bool]$script:veri.favoriler[$t.Yol] }
            'devam' { [bool]$script:veri.konumlar[$t.Yol] }
            'yeni' { $t.Aractan -and -not $script:veri.izlenenler[$t.Yol] }
            'pence' { $t.Aractan }
            default { $true }
        }
        if ($uyar -and $aranan) { $uyar = $tr.CompareInfo.IndexOf($t.Ad, $aranan, [Globalization.CompareOptions]::IgnoreCase) -ge 0 }
        $kart.Visibility = if ($uyar) { 'Visible' } else { 'Collapsed' }
        if ($uyar) { $gorunen++ }
    }
    $ui.Sayi.Text = "$gorunen video"
    $ui.Bos.Visibility = if ($gorunen) { 'Collapsed' } else { 'Visible' }
    if ($gorunen) { return }
    if (-not $ui.Liste.Children.Count) { $b = 'Kitaplığın boş'; $m = 'Yukarıya bir link yapıştır, Pençe kapsın.' }
    elseif ($aranan) { $b = 'Bulunamadı'; $m = "'$aranan' adında bir video yok." }
    else {
        $b, $m = switch ($script:filtre) {
            'favori' { 'Henüz favorin yok', 'Bir kartın üzerine gel ve sol üstteki yıldıza bas.' }
            'devam' { 'Yarıda kalan video yok', 'Bir videoyu yarıda kapatırsan burada kaldığın yerden devam edersin.' }
            'yeni' { 'Hepsini izlemişsin', 'Pençe ile inen her video izlenene kadar burada bekler.' }
            default { 'Pençe ile inen video yok', 'Yukarıya bir link yapıştır.' }
        }
    }
    $ui.BosBaslik.Text = $b
    $ui.BosMetin.Text = $m
}

function Istatistik {
    $kartlar = @($ui.Liste.Children)
    $toplam = 0.0; $hafta = 0; $sinir = (Get-Date).AddDays(-7)
    foreach ($k in $kartlar) { $toplam += $k.Tag.Boyut; if ($k.Tag.Tarih -gt $sinir) { $hafta++ } }
    $ui.StatVideo.Text = "$($kartlar.Count)"
    $ui.StatBoyut.Text = if ($kartlar.Count) { Boyut-Yaz $toplam } else { '0 MB' }
    $ui.StatHafta.Text = "$hafta"
}

function Yenile {
    Tasinanlari-Bul
    $videolar = @(Videolari-Bul)
    $imza = ($videolar | ForEach-Object { "$($_.FullName)|$($_.Length)|$($_.LastWriteTimeUtc.Ticks)" }) -join "`n"
    $imza += "`n$($script:veri.gecmis.Count)"
    if ($imza -ceq $script:imza) { return }
    $script:imza = $imza

    $ui.Liste.Children.Clear()
    $script:kuyruk.Clear()
    foreach ($v in $videolar) {
        $kart = Kart-Yap $v
        [void]$ui.Liste.Children.Add($kart)
        $hazir = Resim-Koy $kart
        Kart-Guncelle $kart
        $a = $kart.Tag.Anahtar
        $isleniyor = $script:resimIsi -and $script:resimIsi.Anahtar -eq $a
        if (-not $hazir -and -not $isleniyor -and -not $script:resimsizler[$a] -and $ffmpeg) {
            $script:kuyruk.Enqueue([pscustomobject]@{ Yol = $v.FullName; Anahtar = $a; Deneme = 1 })
        }
    }
    Kartlari-Sirala
    Kartlari-Diz
    Suz
    Istatistik
    if ($script:kuyruk.Count) { $resimSayaci.Start() }
}

function Video-Var($yol) {
    if (Test-Path -LiteralPath $yol) { return $true }
    Bildir 'Bu dosya artık yerinde değil.' $null
    Yenile
    $false
}

function Klasorde-Goster($yol) {
    if (Video-Var $yol) { Start-Process explorer.exe "/select,`"$yol`"" }
}

function Favori-Degistir($yol) {
    if ($script:veri.favoriler[$yol]) { $script:veri.favoriler.Remove($yol); $ileti = 'Favorilerden çıkarıldı.' }
    else { $script:veri.favoriler[$yol] = $true; $ileti = 'Favorilere eklendi.' }
    Veri-Yaz
    $k = Kart-Bul $yol
    if ($k) { Kart-Guncelle $k }
    Oyn-Yildiz
    if ($script:filtre -eq 'favori') { Suz }
    if (-not $script:calan) { Bildir $ileti $null }
}

function Video-Sil($yol) {
    if (-not (Video-Var $yol)) { return }
    $cevap = [Windows.MessageBox]::Show($pencere, "Bu video Geri Dönüşüm Kutusu'na taşınsın mı?`n`n$(Split-Path -Leaf $yol)", 'Pençe', 'YesNo', 'Question', 'No')
    if ($cevap -ne 'Yes') { return }
    if ($script:calan -eq $yol) { Oynatici-Kapat }
    try {
        [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($yol, 'OnlyErrorDialogs', 'SendToRecycleBin')
        foreach ($k in 'gecmis', 'favoriler', 'konumlar', 'izlenenler', 'kimlikler') { $script:veri[$k].Remove($yol) }
        Veri-Yaz
        Bildir "Geri Dönüşüm Kutusu'na taşındı: $(Split-Path -Leaf $yol)" $null
    } catch { Bildir "Silinemedi: $($_.Exception.Message)" $null }
    Yenile
}

# --- Küçük resimler (ffmpeg, sırayla, arka planda) -------------------------
function Resim-Baslat($is) {
    $gecici = Join-Path $onbellek "$($is.Anahtar).tmp.jpg"
    $once = if ($is.Deneme -eq 1) { '-ss 1 ' } else { '' }     # 1 saniyeden kısa videolarda ikinci deneme baştan alır
    $b = New-Object Diagnostics.ProcessStartInfo
    $b.FileName = $ffmpeg
    $b.Arguments = "-hide_banner -nostdin -nostats -y -protocol_whitelist file,crypto,data $once-i `"$($is.Yol)`" -an -sn -vf `"thumbnail=30,scale=480:-2`" -frames:v 1 `"$gecici`""
    $b.WorkingDirectory = $onbellek
    $b.UseShellExecute = $false
    $b.CreateNoWindow = $true
    $b.RedirectStandardError = $true
    $p = [Diagnostics.Process]::Start($b)
    $script:resimIsi = [pscustomobject]@{ Yol = $is.Yol; Anahtar = $is.Anahtar; Deneme = $is.Deneme; Islem = $p
        Cikti = $p.StandardError.ReadToEndAsync(); Gecici = $gecici; Basladi = Get-Date }
}

function Resim-Bitir {
    $is = $script:resimIsi
    $script:resimIsi = $null
    if ($is.Cikti.Result -match 'Duration: (\d+):(\d\d):(\d\d(?:\.\d+)?)') {
        $sn = [int]$Matches[1] * 3600 + [int]$Matches[2] * 60 + [double]::Parse($Matches[3], $inv)
        [IO.File]::WriteAllText((Join-Path $onbellek "$($is.Anahtar).txt"), $sn.ToString($inv))
    }
    $is.Islem.Dispose()
    if ((Test-Path -LiteralPath $is.Gecici) -and (Get-Item -LiteralPath $is.Gecici).Length -gt 0) {
        Move-Item -LiteralPath $is.Gecici -Destination (Join-Path $onbellek "$($is.Anahtar).jpg") -Force
    } elseif ($is.Deneme -eq 1) {
        Resim-Baslat ([pscustomobject]@{ Yol = $is.Yol; Anahtar = $is.Anahtar; Deneme = 2 })
        return
    } else { $script:resimsizler[$is.Anahtar] = $true }
    foreach ($k in $ui.Liste.Children) {
        if ($k.Tag.Anahtar -eq $is.Anahtar) { [void](Resim-Koy $k); Kart-Guncelle $k }
    }
}

$resimSayaci = New-Object Windows.Threading.DispatcherTimer
$resimSayaci.Interval = [TimeSpan]::FromMilliseconds(120)
$resimSayaci.add_Tick({
    try {
        if ($script:resimIsi) {
            if ($script:resimIsi.Islem.HasExited) { Resim-Bitir }
            elseif (((Get-Date) - $script:resimIsi.Basladi).TotalSeconds -gt 30) { $script:resimIsi.Islem.Kill() }
        }
        elseif ($script:kuyruk.Count) { Resim-Baslat $script:kuyruk.Dequeue() }
        else { $resimSayaci.Stop() }
    } catch {
        if ($script:resimIsi) { $script:resimsizler[$script:resimIsi.Anahtar] = $true; $script:resimIsi = $null }
    }
})

# --- Bildirim --------------------------------------------------------------
$bildirimSayaci = New-Object Windows.Threading.DispatcherTimer
$bildirimSayaci.Interval = [TimeSpan]::FromSeconds(6)
$bildirimSayaci.add_Tick({ $bildirimSayaci.Stop(); $ui.Bildirim.Visibility = 'Collapsed' })

function Bildir([string]$metin, $yol) {
    $ui.BildirimMetin.Text = $metin
    $ui.BildirimIzle.Tag = $yol
    $ui.BildirimIzle.Visibility = if ($yol) { 'Visible' } else { 'Collapsed' }
    $ui.Bildirim.Visibility = 'Visible'
    $bildirimSayaci.Stop()
    $bildirimSayaci.Start()
}

# --- İndirme sırası --------------------------------------------------------
function Linkleri-Bul([string]$metin) {
    if (-not $metin) { return }
    $sonuc = New-Object Collections.Generic.List[string]
    foreach ($m in [regex]::Matches($metin, 'https?://[^\s"<>]+')) {
        $u = $null
        if ([Uri]::TryCreate($m.Value.TrimEnd('.', ',', ';', ')'), [UriKind]::Absolute, [ref]$u) -and $u.Host.Contains('.') -and -not $sonuc.Contains($u.AbsoluteUri)) {
            $sonuc.Add($u.AbsoluteUri)
        }
    }
    $sonuc.ToArray()
}

function Tirnakla([string]$a) {
    '"' + ($a -replace '(\\*)"', '$1$1\"' -replace '(\\+)$', '$1$1') + '"'
}

function Argumanlar($o) {
    $a = @('--ignore-config', '--no-playlist', '--no-mtime', '--windows-filenames', '--encoding', 'utf-8', '--color', 'never',
        '--no-simulate', '--newline', '--progress',
        '--progress-template', 'download:@P@|%(info.vcodec)s|%(progress._percent_str)s|%(progress._speed_str)s|%(progress._eta_str)s',
        '--print', 'before_dl:@T@|%(extractor_key)s|%(thumbnail)s|%(title)s',
        '--print', 'after_move:@F@|%(filepath)s',
        '--ffmpeg-location', (Split-Path $ffmpeg),
        '-P', $Hedef, '-o', '%(title).80s [%(id)s].%(ext)s')
    switch ($o.Bicim) {
        '720' { $a += '--merge-output-format', 'mp4', '--remux-video', 'mp4', '-S', 'vcodec:h264,res:720,lang,quality,fps,hdr:12,acodec:aac' }
        'ses' { $a += '-x', '--audio-format', 'mp3', '--audio-quality', '0', '--embed-thumbnail', '--embed-metadata' }
        default { $a += '-t', 'mp4' }    # her yerde açılan MP4 (H.264) tercih edilir
    }
    $a += '--', $o.Link
    ($a | ForEach-Object { Tirnakla $_ }) -join ' '
}

function Sira-Bul([string]$id) { $script:sira | Where-Object { $_.Id -eq $id } | Select-Object -First 1 }

function Satir-Yaz($o, [string]$metin, [string]$renk) {
    $d = $o.Satir.FindName('Durum')
    $d.Text = $metin
    $d.Foreground = Firca $(if ($renk) { $renk } else { '#8B93A7' })
}

function Satir-Yap($o) {
    $s = [Windows.Markup.XamlReader]::Parse($satirXaml)
    $o.Satir = $s
    $s.FindName('Baslik').Text = "$(Platform $o.Link)  ·  $($o.Link -replace '^https?://(www\.)?', '')"
    Satir-Yaz $o "Sırada  ·  $(Bicim-Adi $o.Bicim)"
    if ($o.Bicim -eq 'ses') { $s.FindName('Yedek').Text = Simge 0xE8D6 }
    $s.FindName('Kaldir').Tag = $o.Id
    $s.FindName('Tekrar').Tag = $o.Id
    $s.FindName('Kaldir').add_Click({ param($d) Sira-Kaldir $d.Tag })
    $s.FindName('Tekrar').add_Click({ param($d) Sira-Tekrar $d.Tag })
}

function Siraya-Ekle([string]$metin) {
    $linkler = @(Linkleri-Bul $metin)
    if (-not $linkler.Count) { $ui.Durum.Text = 'Geçerli bir link bulunamadı. Link http:// veya https:// ile başlamalı.'; return 0 }
    $eklenen = 0
    foreach ($l in $linkler) {
        $script:panoGoruldu[$l] = $true
        if (@($script:sira | Where-Object { $_.Link -eq $l -and $_.Durum -ne 'hata' }).Count) { continue }
        $o = [pscustomobject]@{ Id = [guid]::NewGuid().ToString(); Link = $l; Bicim = $script:veri.ayarlar.bicim; Durum = 'bekliyor'
            Satir = $null; Baslik = ''; Dosyalar = (New-Object Collections.ArrayList); Hata = '' }
        Satir-Yap $o
        $script:sira += $o
        [void]$ui.SiraListesi.Children.Add($o.Satir)
        $eklenen++
    }
    if ($ui.PanoBandi.Tag -and $linkler -contains $ui.PanoBandi.Tag) { $ui.PanoBandi.Visibility = 'Collapsed' }
    $ui.Durum.Text = if ($eklenen -gt 1) { "$eklenen link sıraya eklendi, sırayla inecek." }
                     elseif (-not $eklenen) { 'Bu link zaten sırada.' }
                     else { "Videolar şuraya iner: $Hedef" }
    Siradakini-Baslat
    $eklenen
}

function Satir-Sil($o) {
    $ui.SiraListesi.Children.Remove($o.Satir)
    $script:sira = @($script:sira | Where-Object { $_.Id -ne $o.Id })
}

function Sira-Kaldir([string]$id) {
    $o = Sira-Bul $id
    if (-not $o) { return }
    if ($script:aktif -and $script:aktif.Id -eq $id) {
        Durdur
        $script:aktif = $null
        Bildir 'İndirme iptal edildi. Aynı linki yeniden verirsen kaldığı yerden devam eder.' $null
        $script:imza = $null
        Yenile
    }
    Satir-Sil $o
    Siradakini-Baslat
}

function Sira-Tekrar([string]$id) {
    $o = Sira-Bul $id
    if (-not $o) { return }
    $o.Durum = 'bekliyor'
    $o.Hata = ''
    $o.Satir.FindName('Tekrar').Visibility = 'Collapsed'
    Satir-Yaz $o "Sırada  ·  $(Bicim-Adi $o.Bicim)"
    Siradakini-Baslat
}

function Siradakini-Baslat {
    if ($script:islem) { return }
    $o = $script:sira | Where-Object { $_.Durum -eq 'bekliyor' } | Select-Object -First 1
    if (-not $o) { return }
    if (-not $ytdlp) {
        $o.Durum = 'hata'
        Satir-Yaz $o 'yt-dlp bulunamadı. Kurmak için: winget install yt-dlp.yt-dlp' '#FF7A7A'
        return
    }
    $bilgi = New-Object System.Diagnostics.ProcessStartInfo
    $bilgi.FileName = $ytdlp
    $bilgi.Arguments = Argumanlar $o
    $bilgi.UseShellExecute = $false
    $bilgi.CreateNoWindow = $true
    $bilgi.RedirectStandardOutput = $true
    $bilgi.RedirectStandardError = $true
    $bilgi.StandardOutputEncoding = [System.Text.Encoding]::UTF8
    $bilgi.StandardErrorEncoding = [System.Text.Encoding]::UTF8
    try { $script:islem = [System.Diagnostics.Process]::Start($bilgi) }
    catch {
        $o.Durum = 'hata'
        Satir-Yaz $o "yt-dlp başlatılamadı: $($_.Exception.Message)" '#FF7A7A'
        return
    }
    $script:okuyucular = @($script:islem.StandardOutput, $script:islem.StandardError) |
        ForEach-Object { @{ Akis = $_; Gorev = $_.ReadLineAsync() } }
    $script:aktif = $o
    $o.Durum = 'iniyor'
    $o.Dosyalar.Clear()
    $cubuk = $o.Satir.FindName('Cubuk')
    $cubuk.Visibility = 'Visible'
    $cubuk.IsIndeterminate = $true
    $o.Satir.FindName('Kaldir').ToolTip = 'İndirmeyi iptal et'
    Satir-Yaz $o 'Video aranıyor...'
    $ui.Guncelle.Visibility = 'Collapsed'
    Set-Content -LiteralPath $gunluk -Value "$(Get-Date -Format s)  $($o.Link)" -Encoding UTF8 -ErrorAction SilentlyContinue
    $sayac.Start()
}

function Birim([string]$s) { ($s.Trim() -replace 'KiB', 'KB' -replace 'MiB', 'MB' -replace 'GiB', 'GB') }

function Satir-Isle([string]$satir) {
    $o = $script:aktif
    if (-not $o) { return }
    if ($satir.StartsWith('@P@|')) {
        $p = $satir.Split('|')
        if ($p[2] -match '([\d.]+)%') {
            $yuzde = [int][double]::Parse($Matches[1], $inv)
            $cubuk = $o.Satir.FindName('Cubuk')
            $cubuk.IsIndeterminate = $false
            $cubuk.Value = [Math]::Min(100, $yuzde)
            $ne = if ($o.Bicim -eq 'ses' -or $p[1] -eq 'none') { 'Ses' } else { 'Video' }
            $metin = "$ne iniyor  ·  %$yuzde"
            if ($p.Count -gt 3 -and $p[3] -match '\d') { $metin += "  ·  $(Birim $p[3])" }
            if ($p.Count -gt 4 -and $p[4] -match '^\s*\d') { $metin += "  ·  $($p[4].Trim()) kaldı" }
            Satir-Yaz $o $metin
        }
        return
    }
    if ($satir.StartsWith('@T@|')) {
        $p = $satir.Split([char[]]'|', 4)
        if ($p.Count -ge 4 -and $p[3] -and $p[3] -ne 'NA') {
            $o.Baslik = $p[3]
            $o.Satir.FindName('Baslik').Text = $p[3]
        }
        if ($p.Count -ge 3 -and $p[2] -match '^https?://') {
            $r = Resim-Yukle $p[2] 208
            if ($r) { $o.Satir.FindName('Resim').Source = $r }
        }
        return
    }
    if ($satir.StartsWith('@F@|')) { [void]$o.Dosyalar.Add($satir.Substring(4)) }
    elseif ($satir -match '^\[(Merger|VideoRemuxer|VideoConvertor)\]') {
        $o.Satir.FindName('Cubuk').IsIndeterminate = $true
        Satir-Yaz $o 'Görüntü ve ses birleştiriliyor...'
    }
    elseif ($satir -match '^\[ExtractAudio\]') {
        $o.Satir.FindName('Cubuk').IsIndeterminate = $true
        Satir-Yaz $o 'MP3 hazırlanıyor...'
    }
    elseif ($satir.StartsWith('ERROR:')) { $o.Hata = $satir.Substring(6).Trim() }
    Add-Content -LiteralPath $gunluk -Value $satir -Encoding UTF8 -ErrorAction SilentlyContinue
}

function Bitir {
    $sayac.Stop()
    $kod = $script:islem.ExitCode
    $script:islem.Dispose()
    $script:islem = $null
    $o = $script:aktif
    $script:aktif = $null

    # Hata olsa bile inmiş dosyalar (liste indirmelerinde) kitaplığa yazılır.
    foreach ($d in $o.Dosyalar) { $script:veri.gecmis[$d] = $o.Link }
    if ($o.Dosyalar.Count) { Veri-Yaz }
    $script:imza = $null
    Yenile

    if ($kod -eq 0 -and $o.Dosyalar.Count) {
        Satir-Sil $o
        $son = $o.Dosyalar[$o.Dosyalar.Count - 1]
        $ad = if ($o.Baslik) { $o.Baslik } else { [IO.Path]::GetFileNameWithoutExtension($son) }
        $ek = if ($o.Dosyalar.Count -gt 1) { " (+$($o.Dosyalar.Count - 1) dosya)" } else { '' }
        Bildir "Pençe kaptı: $ad$ek" $son
        $ui.Kaydirma.ScrollToTop()
        [System.Media.SystemSounds]::Asterisk.Play()
    } else {
        $o.Durum = 'hata'
        $aciklama = switch -Regex ($o.Hata) {
            'Unsupported URL|No video' { 'Bu sayfada indirilebilir video bulunamadı.'; break }
            'log.?in\b|sign in|cookies|\bprivate\b|\bage\b|age.restricted' { 'Bu video giriş istiyor olabilir (gizli hesap, yaş sınırı vb.).'; break }
            'HTTP Error 404' { 'Linkteki sayfa bulunamadı. Linki kontrol et.'; break }
            default { 'İndirilemedi. İndiriciyi güncelleyip tekrar dene.' }
        }
        Satir-Yaz $o $aciklama '#FF8A8A'
        $o.Satir.FindName('Durum').ToolTip = if ($o.Hata) { $o.Hata } else { $null }
        $o.Satir.FindName('Cubuk').Visibility = 'Hidden'
        $o.Satir.FindName('Tekrar').Visibility = 'Visible'
        $o.Satir.FindName('Kaldir').ToolTip = 'Kaldır'
        $ui.Guncelle.Visibility = 'Visible'
        [System.Media.SystemSounds]::Hand.Play()
    }
    Siradakini-Baslat
}

function Durdur {
    $sayac.Stop()
    # yt-dlp alt süreçler (ffmpeg dahil) açtığı için süreç ağacı birlikte kapatılır.
    if ($script:islem -and -not $script:islem.HasExited) {
        $k = New-Object Diagnostics.ProcessStartInfo 'taskkill.exe', "/PID $($script:islem.Id) /T /F"
        $k.UseShellExecute = $false; $k.CreateNoWindow = $true
        [void][Diagnostics.Process]::Start($k).WaitForExit(5000)
    }
    $script:islem = $null
}

# yt-dlp çıktısı pencereyi dondurmadan buradan okunur.
$sayac = New-Object Windows.Threading.DispatcherTimer
$sayac.Interval = [TimeSpan]::FromMilliseconds(100)
$sayac.add_Tick({
    foreach ($o in $script:okuyucular) {
        while ($o.Gorev -and $o.Gorev.IsCompleted) {
            $satir = $o.Gorev.Result
            if ($null -eq $satir) { $o.Gorev = $null }
            else { Satir-Isle $satir; $o.Gorev = $o.Akis.ReadLineAsync() }
        }
    }
    if ($script:islem -and $script:islem.HasExited -and -not ($script:okuyucular | Where-Object { $_.Gorev })) { Bitir }
})

# --- Pano ------------------------------------------------------------------
function Pano-Kontrol {
    if ($script:calan) { return }
    try { $metin = [Windows.Clipboard]::GetText() } catch { return }
    $l = @(Linkleri-Bul $metin) | Select-Object -First 1
    if (-not $l -or $script:panoGoruldu[$l]) { return }
    $script:panoGoruldu[$l] = $true
    if ($script:veri.gecmis.Values -contains $l) { return }
    if (@($script:sira | Where-Object { $_.Link -eq $l }).Count) { return }
    $ui.PanoLink.Text = $l
    $ui.PanoBandi.Tag = $l
    $ui.PanoBandi.Visibility = 'Visible'
}

# --- Oynatıcı --------------------------------------------------------------
function Kontroller([bool]$goster) {
    if ($script:kontrolAcik -eq $goster) { return }
    $script:kontrolAcik = $goster
    $hedefDeger = if ($goster) { 1.0 } else { 0.0 }
    $ms = if ($goster) { 120 } else { 450 }
    foreach ($k in $ui.OynUst, $ui.OynAlt) {
        $k.BeginAnimation([Windows.UIElement]::OpacityProperty,
            (New-Object Windows.Media.Animation.DoubleAnimation($hedefDeger, (New-Object Windows.Duration([TimeSpan]::FromMilliseconds($ms))))))
    }
    if ($goster) { $ui.Oynatici.ClearValue([Windows.FrameworkElement]::CursorProperty) }
    else { $ui.Oynatici.Cursor = [Windows.Input.Cursors]::None }
}

function Oyn-Yildiz {
    if (-not $script:calan) { return }
    if ($script:veri.favoriler[$script:calan]) { $ui.OynYildiz.Content = Simge 0xE735; $ui.OynYildiz.Foreground = Firca '#FFB347'; $ui.OynYildiz.ToolTip = 'Favorilerden çıkar' }
    else { $ui.OynYildiz.Content = Simge 0xE734; $ui.OynYildiz.Foreground = [Windows.Media.Brushes]::White; $ui.OynYildiz.ToolTip = 'Favorilere ekle' }
}

function Ses-Simgesi {
    $ui.SesDugme.Content = if ($ui.Medya.IsMuted -or $ui.Medya.Volume -le 0) { Simge 0xE74F } else { Simge 0xE767 }
}

function Ses-Ayarla([double]$v) {
    # Sınırlar 0.0 ve 1.0 yazılmalı: tam sayı yazılırsa PowerShell ses düzeyini de tam sayıya yuvarlar.
    $v = [Math]::Round([Math]::Min(1.0, [Math]::Max(0.0, $v)), 2)
    $ui.Medya.IsMuted = $false
    $ui.Medya.Volume = $v
    if ([Math]::Abs($ui.SesCubugu.Value - $v) -gt 0.001) { $ui.SesCubugu.Value = $v }
    $script:veri.ayarlar.ses = $v
    Ses-Simgesi
}

function Video-Bilgi([string]$yol) {
    # ffprobe ile boyut, süre, döndürme ve ses/görüntü akışı var mı.
    $sonuc = [pscustomobject]@{ Genislik = 0; Yukseklik = 0; Sure = 0.0; Ses = $false; Goruntu = $false }
    $ffprobe = if ($ffmpeg) { Join-Path (Split-Path $ffmpeg) 'ffprobe.exe' } else { $null }
    if (-not $ffprobe -or -not (Test-Path -LiteralPath $ffprobe)) { return $sonuc }
    try {
        $b = New-Object Diagnostics.ProcessStartInfo
        $b.FileName = $ffprobe
        $b.Arguments = "-v error -protocol_whitelist file -show_entries stream=codec_type,width,height:stream_disposition=attached_pic:stream_tags=rotate:stream_side_data=rotation:format=duration -of json `"$yol`""
        $b.UseShellExecute = $false; $b.CreateNoWindow = $true
        $b.RedirectStandardOutput = $true; $b.StandardOutputEncoding = [Text.Encoding]::UTF8
        $p = [Diagnostics.Process]::Start($b)
        $metin = $p.StandardOutput.ReadToEnd()
        [void]$p.WaitForExit(5000)
        $j = ConvertFrom-Json $metin
        if ($j.format.duration) { $sonuc.Sure = [double]::Parse($j.format.duration, $inv) }
        foreach ($a in $j.streams) {
            if ($a.codec_type -eq 'audio') { $sonuc.Ses = $true }
            if ($a.codec_type -eq 'video' -and -not $sonuc.Goruntu -and -not ($a.disposition -and $a.disposition.attached_pic -eq 1)) {
                $sonuc.Goruntu = $true
                $w = [int]$a.width; $h = [int]$a.height
                $don = 0
                if ($a.side_data_list) { foreach ($sd in $a.side_data_list) { if ($null -ne $sd.rotation) { $don = [int]$sd.rotation } } }
                if (-not $don -and $a.tags -and $a.tags.rotate) { $don = [int]$a.tags.rotate }
                if ([Math]::Abs($don) % 180 -eq 90) { $w, $h = $h, $w }
                $sonuc.Genislik = $w; $sonuc.Yukseklik = $h
            }
        }
    } catch {}
    $sonuc
}

function Goruntu-Hazirla {
    # Görüntü katmanı ilk oynatmada bir kez derlenir.
    if ($script:goruntu) { return $true }
    if (-not $ffmpeg -or $script:goruntuYok) { return $false }
    try {
        Add-Type -AssemblyName System.Xaml
        $referanslar = @([Windows.Media.Imaging.WriteableBitmap].Assembly.Location, [Windows.DependencyObject].Assembly.Location,
            [Windows.Controls.MediaElement].Assembly.Location, [System.Xaml.XamlSchemaContext].Assembly.Location, 'System.dll')
        if (-not ('PenceGoruntu' -as [type])) {
            Add-Type -TypeDefinition ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'goruntu.cs'))) -ReferencedAssemblies $referanslar
        }
        $script:goruntu = New-Object PenceGoruntu($ffmpeg, $ui.Medya)
        return $true
    } catch {
        $script:goruntuYok = $true
        Add-Content -LiteralPath $gunluk -Value "GÖRÜNTÜ KATMANI KURULAMADI: $($_.Exception.Message)" -Encoding UTF8 -ErrorAction SilentlyContinue
        return $false
    }
}

function Konum {
    if ($script:goruntuAcik) { return $script:goruntu.Saat }
    $ui.Medya.Position.TotalSeconds
}

function Oynat([string]$yol) {
    if (-not (Video-Var $yol)) { return }
    $onceki = $script:calan
    if ($onceki) { Konum-Kaydet; Oynatma-Durdur }
    $kart = Kart-Bul $yol
    $script:calan = $yol
    $script:bilgi = Video-Bilgi $yol
    $script:sureSn = $script:bilgi.Sure
    $script:medyaAcik = $false
    $script:acilis = Get-Date
    $ui.OynBaslik.Text = if ($kart) { $kart.Tag.Baslik } else { [IO.Path]::GetFileNameWithoutExtension($yol) }
    $ui.OynBilgi.Text = if ($kart) { $kart.FindName('Bilgi').Text } else { '' }
    $ui.OynHata.Visibility = 'Collapsed'
    $ui.Kapak.Source = if ($kart) { $kart.FindName('Resim').Source } else { $null }
    $ui.Kapak.Visibility = if ($script:bilgi.Goruntu -or -not $ui.Kapak.Source) { 'Collapsed' } else { 'Visible' }
    $ui.SesSimge.Visibility = if (-not $script:bilgi.Goruntu -and -not $ui.Kapak.Source) { 'Visible' } else { 'Collapsed' }
    $ui.Zaman.Maximum = [Math]::Max(1.0, [double]$script:sureSn)
    $ui.Toplam.Text = if ($script:sureSn -gt 0) { Sure-Yaz $script:sureSn } else { '' }

    # Kaldığı yer
    $bas = 0.0
    $k = $script:veri.konumlar[$yol]
    if ($k -and [double]$k -gt 5 -and ($script:sureSn -le 0 -or [double]$k -lt $script:sureSn - 5)) { $bas = [double]$k }
    $script:baslangic = $bas
    $ui.Zaman.Value = $bas
    $ui.Gecen.Text = Sure-Yaz $bas

    # Görüntü: ffmpeg ile (Windows'un eski video altyapısına güvenmeden)
    $script:goruntuAcik = $false
    if ($script:bilgi.Goruntu -and $script:bilgi.Genislik -gt 0 -and (Goruntu-Hazirla)) {
        $o = [Math]::Min(1.0, [Math]::Min(1920.0 / $script:bilgi.Genislik, 1080.0 / $script:bilgi.Yukseklik))
        $w = [Math]::Max(2, 2 * [int][Math]::Floor($script:bilgi.Genislik * $o / 2))
        $h = [Math]::Max(2, 2 * [int][Math]::Floor($script:bilgi.Yukseklik * $o / 2))
        $script:goruntu.MedyaSaati = $script:bilgi.Ses
        $script:goruntu.HizAyarla($script:hiz)
        $ui.Goruntu.Source = $script:goruntu.Ac($yol, $w, $h, $bas)
        $ui.Goruntu.Visibility = 'Visible'
        $script:goruntuAcik = $true
        $script:goruntu.KronoBaslat()
    } else { $ui.Goruntu.Visibility = 'Collapsed' }

    # Ses: MediaElement ile (aynı zamanda saat)
    $ui.Medya.Volume = [double]$script:veri.ayarlar.ses
    $ui.SesCubugu.Value = $ui.Medya.Volume
    Ses-Simgesi
    if ($script:bilgi.Ses -or -not $script:goruntuAcik) {
        $ui.Medya.Source = Dosya-Uri $yol
        $ui.Medya.SpeedRatio = $script:hiz
        $ui.Medya.Play()
    }
    $ui.Oynatici.Visibility = 'Visible'
    $script:oynuyor = $true
    $ui.OynatDurdur.Content = Simge 0xE769
    if ($bas -gt 0) { Bildir "Kaldığın yerden devam ediyor: $(Sure-Yaz $bas)" $null } else { $ui.Bildirim.Visibility = 'Collapsed' }

    $script:veri.izlenenler[$yol] = (Get-Date).ToString('s')
    Veri-Yaz
    foreach ($y in @($onceki, $yol)) { if ($y) { $kk = Kart-Bul $y; if ($kk) { Kart-Guncelle $kk } } }
    Oyn-Yildiz
    $script:kontrolAcik = $false
    Kontroller $true
    $script:sonHareket = Get-Date
    [void]$ui.Oynatici.Focus()
    $oynSayac.Start()
}

function Oynatma-Durdur {
    if ($script:goruntuAcik) { $script:goruntu.Kapat(); $script:goruntuAcik = $false }
    $ui.Goruntu.Source = $null
    $ui.Medya.Stop()
    $ui.Medya.Close()
    $ui.Medya.Source = $null
}

function Konum-Kaydet {
    if (-not $script:calan) { return }
    # Ses henüz açılmadıysa konum güvenilir değil; kaydı bozma.
    if ($script:bilgi.Ses -and -not $script:medyaAcik) { return }
    $pos = Konum
    if ($script:sureSn -gt 0) {
        if ($pos -gt 5 -and $pos -lt $script:sureSn - 5) { $script:veri.konumlar[$script:calan] = [Math]::Round($pos, 1) }
        else { $script:veri.konumlar.Remove($script:calan) }
        $k = Kart-Bul $script:calan
        if ($k -and $k.Tag.SureSn -le 0) { $k.Tag.SureSn = $script:sureSn }
    }
    Veri-Yaz
}

function Oynatici-Kapat {
    $ui.HizMenu.IsOpen = $false
    if (-not $script:calan) { $ui.Oynatici.Visibility = 'Collapsed'; return }
    Konum-Kaydet
    $yol = $script:calan
    $script:calan = $null
    $oynSayac.Stop()
    Oynatma-Durdur
    $script:oynuyor = $false
    $ui.Oynatici.Visibility = 'Collapsed'
    $ui.Oynatici.ClearValue([Windows.FrameworkElement]::CursorProperty)
    $k = Kart-Bul $yol
    if ($k) { Kart-Guncelle $k }
    Suz
    if ($k -and $k.Visibility -eq 'Visible') { $k.BringIntoView(); [void]$k.FindName('Oynat').Focus() }
    else { [void]$ui.Kutu.Focus() }
}

function Oynat-Duraklat {
    if (-not $script:calan) { return }
    if ($script:oynuyor) {
        $ui.Medya.Pause()
        if ($script:goruntuAcik) { $script:goruntu.KronoDurdur() }
        $script:oynuyor = $false
        $ui.OynatDurdur.Content = Simge 0xE768
    } else {
        if ($script:bitti) { Sar 0; $script:bitti = $false }
        $ui.Medya.Play()
        if ($script:goruntuAcik) { $script:goruntu.KronoBaslat() }
        $script:oynuyor = $true
        $ui.OynatDurdur.Content = Simge 0xE769
    }
    Kontroller $true
    $script:sonHareket = Get-Date
}

function Sar([double]$t) {
    if ($script:sureSn -gt 0) { $t = [Math]::Min($script:sureSn - 0.3, $t) }
    $t = [Math]::Max(0.0, $t)
    if ($ui.Medya.Source) { $ui.Medya.Position = [TimeSpan]::FromSeconds($t) }
    if ($script:goruntuAcik) { $script:goruntu.Sar($t) }
    $ui.Zaman.Value = $t
    $ui.Gecen.Text = Sure-Yaz $t
}

function Atla([double]$sn) {
    if ($script:sureSn -le 0) { return }
    Sar ((Konum) + $sn)
}

function Bitis {
    $script:veri.konumlar.Remove($script:calan)
    Veri-Yaz
    if (Komsu 1) { return }
    $ui.Medya.Pause()
    if ($script:goruntuAcik) { $script:goruntu.KronoDurdur() }
    $script:oynuyor = $false
    $script:bitti = $true
    $ui.OynatDurdur.Content = Simge 0xE768
    Kontroller $true
}

function Komsu([int]$yon) {
    $yollar = @($ui.Liste.Children | Where-Object { $_.Visibility -eq 'Visible' } | ForEach-Object { $_.Tag.Yol })
    $i = [Array]::IndexOf($yollar, $script:calan)
    $j = $i + $yon
    if ($i -ge 0 -and $j -ge 0 -and $j -lt $yollar.Count) { Oynat $yollar[$j]; return $true }
    Bildir $(if ($yon -gt 0) { 'Listenin sonundasın.' } else { 'Listenin başındasın.' }) $null
    $false
}

function Tam-Ekran {
    if ($pencere.WindowStyle -eq 'None') { $pencere.WindowStyle = 'SingleBorderWindow' }
    else { $pencere.WindowState = 'Normal'; $pencere.WindowStyle = 'None'; $pencere.WindowState = 'Maximized' }
    $ui.TamEkran.Content = if ($pencere.WindowStyle -eq 'None') { Simge 0xE73F } else { Simge 0xE740 }
}

$oynSayac = New-Object Windows.Threading.DispatcherTimer
$oynSayac.Interval = [TimeSpan]::FromMilliseconds(200)
$oynSayac.add_Tick({
    if (-not $script:calan) { return }
    $pos = Konum
    if (-not $script:surukle -and $script:sureSn -gt 0) {
        $ui.Zaman.Value = [Math]::Min($pos, $ui.Zaman.Maximum)
        $ui.Gecen.Text = Sure-Yaz $pos
    }
    # Sessiz videolarda bitişi saat söyler.
    if ($script:oynuyor -and $script:goruntuAcik -and -not $script:goruntu.MedyaSaati -and $script:sureSn -gt 0 -and $pos -ge $script:sureSn - 0.05) { Bitis; return }
    # Hiç kare gelmediyse ve ses de yoksa dosya oynatılamıyor demektir.
    if ($script:goruntuAcik -and $script:goruntu.CizilenKare -eq 0 -and -not $script:medyaAcik -and ((Get-Date) - $script:acilis).TotalSeconds -gt 5) {
        $ui.OynHata.Visibility = 'Visible'
    }
    if ($script:oynuyor -and $script:kontrolAcik -and -not $ui.HizMenu.IsOpen -and -not $ui.OynAlt.IsMouseOver -and -not $ui.OynUst.IsMouseOver -and
        ((Get-Date) - $script:sonHareket).TotalSeconds -gt 2.5) { Kontroller $false }
})

$ui.Medya.add_MediaOpened({
    $script:medyaAcik = $true
    if ($script:sureSn -le 0 -and $ui.Medya.NaturalDuration.HasTimeSpan) {
        $script:sureSn = $ui.Medya.NaturalDuration.TimeSpan.TotalSeconds
        $ui.Zaman.Maximum = [Math]::Max(1.0, [double]$script:sureSn)
        $ui.Toplam.Text = Sure-Yaz $script:sureSn
    }
    $ui.Medya.SpeedRatio = $script:hiz
    if ($script:goruntuAcik -and -not $script:goruntu.MedyaSaati -and $script:bilgi.Ses) {
        # Ses geç açıldı: görüntü kendi saatiyle ilerlemişti, sesi oraya getirip saati sese bağla.
        $ui.Medya.Position = [TimeSpan]::FromSeconds($script:goruntu.Saat)
        $script:goruntu.MedyaSaati = $true
    }
    elseif ($script:baslangic -gt 0) { $ui.Medya.Position = [TimeSpan]::FromSeconds($script:baslangic) }
    if ($script:goruntuAcik -and -not $script:oynuyor) { $ui.Medya.Pause() }
})
$ui.Medya.add_MediaEnded({ if (-not $script:goruntuAcik -or $script:goruntu.MedyaSaati) { Bitis } })
$ui.Medya.add_MediaFailed({
    if ($script:medyaAcik) { return }     # ses açıldıysa görüntü tarafındaki hatalar önemsiz
    if ($script:goruntuAcik) {
        # Ses çalınamıyor: görüntü kendi saatiyle sessiz sürer.
        $script:goruntu.MedyaSaati = $false
        if ($script:oynuyor) { $script:goruntu.KronoBaslat() }
        return
    }
    $script:oynuyor = $false
    $ui.OynHata.Visibility = 'Visible'
    Kontroller $true
})
$ui.OynHataDis.add_Click({ if ($script:calan) { try { [void][Diagnostics.Process]::Start($script:calan) } catch {} } })

$ui.Oynatici.add_PreviewMouseMove({ param($s, $e)
    $p = $e.GetPosition($ui.Oynatici)
    if ($script:sonFare -and ([Math]::Abs($p.X - $script:sonFare.X) + [Math]::Abs($p.Y - $script:sonFare.Y)) -lt 3) { return }
    $script:sonFare = $p
    $script:sonHareket = Get-Date
    Kontroller $true
})
$ui.TiklamaAlani.add_MouseLeftButtonDown({ param($s, $e)
    if ($e.ClickCount -eq 2) { Oynat-Duraklat; Tam-Ekran } else { Oynat-Duraklat }
})
$ui.OynKapat.add_Click({ Oynatici-Kapat })
$ui.OynatDurdur.add_Click({ Oynat-Duraklat })
$ui.Onceki.add_Click({ [void](Komsu -1) })
$ui.Sonraki.add_Click({ [void](Komsu 1) })
$ui.SesDugme.add_Click({ $ui.Medya.IsMuted = -not $ui.Medya.IsMuted; Ses-Simgesi })
$ui.SesCubugu.add_ValueChanged({ if ([Math]::Abs($ui.SesCubugu.Value - $ui.Medya.Volume) -gt 0.001) { Ses-Ayarla $ui.SesCubugu.Value } })
function Hiz-Yaz([double]$h) { $h.ToString('0.##', $tr) + 'x' }
function Hiz-Isaretle {
    foreach ($d in $ui.HizListe.Children) {
        $secili = [double]$d.Tag -eq $script:hiz
        $d.Foreground = Firca $(if ($secili) { '#FF923C' } else { '#ECEEF4' })
        $d.FontWeight = if ($secili) { 'Bold' } else { 'Normal' }
    }
}
function Hiz-Sec([double]$h) {
    $script:hiz = $h
    $ui.Medya.SpeedRatio = $h
    if ($script:goruntuAcik) { $script:goruntu.HizAyarla($h) }
    $ui.Hiz.Content = Hiz-Yaz $h
    $ui.HizMenu.IsOpen = $false
    $script:sonHareket = Get-Date
}
foreach ($h in 2.0, 1.75, 1.5, 1.25, 1.0, 0.75, 0.5) {
    $d = New-Object Windows.Controls.Button
    $d.Style = $pencere.FindResource('IkonDugme')
    $d.Width = 92; $d.Height = 34; $d.Margin = New-Object Windows.Thickness(0)
    $d.FontFamily = New-Object Windows.Media.FontFamily('Segoe UI')
    $d.FontSize = 14
    $d.Content = Hiz-Yaz $h
    $d.Tag = $h
    [Windows.Automation.AutomationProperties]::SetName($d, "Hız $(Hiz-Yaz $h)")
    $d.add_Click({ param($s) Hiz-Sec $s.Tag })
    [void]$ui.HizListe.Children.Add($d)
}
$ui.Hiz.add_Click({ Hiz-Isaretle; $ui.HizMenu.IsOpen = $true })
$ui.OynYildiz.add_Click({ if ($script:calan) { Favori-Degistir $script:calan } })
$ui.OynKlasor.add_Click({ if ($script:calan) { if ($script:oynuyor) { Oynat-Duraklat }; Klasorde-Goster $script:calan } })
$ui.TamEkran.add_Click({ Tam-Ekran })
$ui.Zaman.add_PreviewMouseLeftButtonDown({ $script:surukle = $true })
$ui.Zaman.add_PreviewMouseLeftButtonUp({
    if ($script:sureSn -gt 0) { Sar $ui.Zaman.Value }
    $script:surukle = $false
})
$ui.Zaman.add_ValueChanged({ if ($script:surukle) { $ui.Gecen.Text = Sure-Yaz $ui.Zaman.Value } })

# --- Olaylar ---------------------------------------------------------------
# Yapıştırmak ya da bırakmak yalnız kutuyu doldurur; indirme yalnız Pençele ile başlar.
function Kutuya-Ekle([string]$metin) {
    $yeni = @(Linkleri-Bul $metin)
    if (-not $yeni.Count) { return $false }
    $kalan = $ui.Kutu.Text.Remove($ui.Kutu.SelectionStart, $ui.Kutu.SelectionLength)
    $ui.Kutu.Text = @(Linkleri-Bul "$kalan $($yeni -join ' ')") -join ' '
    $ui.Kutu.CaretIndex = $ui.Kutu.Text.Length
    [void]$ui.Kutu.Focus()
    $ui.Durum.Text = "Biçimi seç, sonra Pençele'ye bas."
    $true
}
$ui.Kutu.add_TextChanged({
    $ui.LinkIpucu.Visibility = if ($ui.Kutu.Text) { 'Collapsed' } else { 'Visible' }
})
# Tek satırlık kutu çok satırlı yapıştırmada yalnız ilk satırı alır; linkler burada birleştirilir.
[Windows.DataObject]::AddPastingHandler($ui.Kutu, [Windows.DataObjectPastingEventHandler]{ param($s, $e)
    $t = [string]$e.DataObject.GetData([Windows.DataFormats]::UnicodeText)
    if (Kutuya-Ekle $t) { $e.CancelCommand() }
})
$ui.Indir.add_Click({ if ((Siraya-Ekle $ui.Kutu.Text) -gt 0) { $ui.Kutu.Clear() }; [void]$ui.Kutu.Focus() })
$ui.PanoIndir.add_Click({ [void](Kutuya-Ekle $ui.PanoBandi.Tag); $ui.PanoBandi.Visibility = 'Collapsed' })
$ui.PanoKapat.add_Click({ $ui.PanoBandi.Visibility = 'Collapsed' })
$ui.BildirimIzle.add_Click({ $y = $ui.BildirimIzle.Tag; $ui.Bildirim.Visibility = 'Collapsed'; if ($y) { Oynat $y } })
$ui.BildirimKapat.add_Click({ $ui.Bildirim.Visibility = 'Collapsed' })
$ui.Guncelle.add_Click({ Start-Process cmd.exe '/k winget upgrade --id yt-dlp.yt-dlp --exact' })
$ui.Klasor.add_Click({ Start-Process explorer.exe "`"$Hedef`"" })
$ui.Sirala.add_Click({
    $i = [Array]::IndexOf($script:siraDongusu, [string]$script:veri.ayarlar.siralama)
    $script:veri.ayarlar.siralama = $script:siraDongusu[($i + 1) % $script:siraDongusu.Count]
    Veri-Yaz
    Kartlari-Sirala
})
$ui.Ara.add_TextChanged({
    $ui.AraIpucu.Visibility = if ($ui.Ara.Text) { 'Collapsed' } else { 'Visible' }
    Suz
})
foreach ($c in $ui.FiltreTumu, $ui.FiltreFavori, $ui.FiltreDevam, $ui.FiltreYeni, $ui.FiltrePence) {
    $c.add_Checked({ param($s) $script:filtre = $s.Tag; Suz })
}
foreach ($c in $ui.BicimEnIyi, $ui.Bicim720, $ui.BicimSes) {
    $c.add_Checked({ param($s) $script:veri.ayarlar.bicim = $s.Tag; Veri-Yaz })
}
$ui.Kaydirma.add_SizeChanged({ Kartlari-Diz })

# Sürükle bırak: tarayıcıdan link ya da metin bırakılabilir.
function Surukle-Metni($veri) {
    foreach ($tur in 'UnicodeText', 'Text') {
        if ($veri.GetDataPresent($tur)) { $t = [string]$veri.GetData($tur); if ($t) { return $t } }
    }
    if ($veri.GetDataPresent('UniformResourceLocatorW')) {
        try { $m = $veri.GetData('UniformResourceLocatorW'); return [Text.Encoding]::Unicode.GetString($m.ToArray()).TrimEnd([char]0) } catch {}
    }
    $null
}
$pencere.add_PreviewDragOver({ param($s, $e)
    if (@(Linkleri-Bul (Surukle-Metni $e.Data)).Count) { $e.Effects = 'Copy'; $ui.SurukleKatmani.Visibility = 'Visible' }
    else { $e.Effects = 'None' }
    $e.Handled = $true
})
$pencere.add_PreviewDragLeave({ param($s, $e)
    $p = $e.GetPosition($pencere)
    if ($p.X -le 0 -or $p.Y -le 0 -or $p.X -ge $pencere.ActualWidth -or $p.Y -ge $pencere.ActualHeight) { $ui.SurukleKatmani.Visibility = 'Collapsed' }
})
$pencere.add_PreviewDrop({ param($s, $e)
    $ui.SurukleKatmani.Visibility = 'Collapsed'
    $t = Surukle-Metni $e.Data
    if ($t) { [void](Kutuya-Ekle $t) }
    $e.Handled = $true
})

$pencere.add_PreviewKeyDown({ param($s, $e)
    $ctrl = [Windows.Input.Keyboard]::Modifiers -eq 'Control'
    $yaziKutusunda = $ui.Kutu.IsKeyboardFocused -or $ui.Ara.IsKeyboardFocused
    if ($ctrl -and $e.Key -eq 'V' -and -not $yaziKutusunda) {
        # İmleç nerede olursa olsun Ctrl+V linki kutuya yazar.
        try { $pano = [Windows.Clipboard]::GetText() } catch { $pano = '' }
        if (Kutuya-Ekle $pano) { $e.Handled = $true }
        return
    }
    if ($ui.HizMenu.IsOpen -and $e.Key -eq 'Escape') { $ui.HizMenu.IsOpen = $false; $e.Handled = $true; return }
    if ($script:calan) {
        $islendi = $true
        switch ($e.Key) {
            'Space' { Oynat-Duraklat } 'K' { Oynat-Duraklat }
            'Left' { Atla -5 } 'Right' { Atla 5 } 'J' { Atla -10 } 'L' { Atla 10 }
            'Up' { Ses-Ayarla ($ui.Medya.Volume + 0.05) } 'Down' { Ses-Ayarla ($ui.Medya.Volume - 0.05) }
            'M' { $ui.Medya.IsMuted = -not $ui.Medya.IsMuted; Ses-Simgesi }
            'F' { Tam-Ekran } 'F11' { Tam-Ekran }
            'N' { [void](Komsu 1) } 'P' { [void](Komsu -1) }
            'Escape' { if ($pencere.WindowStyle -eq 'None') { Tam-Ekran } else { Oynatici-Kapat } }
            default { $islendi = $false }
        }
        if ($islendi) { $script:sonHareket = Get-Date; Kontroller $true; $e.Handled = $true }
        return
    }
    if ($e.Key -eq 'F11') { Tam-Ekran; $e.Handled = $true }
    elseif ($e.Key -eq 'Escape' -and $pencere.WindowStyle -eq 'None') { Tam-Ekran; $e.Handled = $true }
    elseif ($ctrl -and $e.Key -eq 'F') { [void]$ui.Ara.Focus(); $ui.Ara.SelectAll(); $e.Handled = $true }
})

$pencere.Dispatcher.add_UnhandledException({ param($s, $e)
    $e.Handled = $true
    try { Add-Content -LiteralPath $gunluk -Value "ARAYÜZ HATASI: $($e.Exception.Message)" -Encoding UTF8 } catch {}
    try { Bildir "Beklenmeyen bir sorun oldu: $($e.Exception.Message)" $null } catch {}
})
$pencere.add_Activated({ Yenile; Pano-Kontrol })   # dışarıda eklenen/silinen videolar ve panodaki link
$pencere.add_Loaded({
    Yenile
    if ($Url) { [void](Kutuya-Ekle $Url) }
})
$pencere.add_ContentRendered({
    [void]$pencere.Activate()
    [void]$ui.Kutu.Focus()
})
$pencere.add_Closing({ param($s, $e)
    if ($script:islem) {
        $cevap = [Windows.MessageBox]::Show($pencere, 'İndirme sürüyor. Durdurup kapatılsın mı?', 'Pençe', 'YesNo', 'Question')
        if ($cevap -ne 'Yes') { $e.Cancel = $true; return }
        Durdur
    }
    if ($script:calan) { Konum-Kaydet; Oynatma-Durdur }
    Veri-Yaz
    $resimSayaci.Stop()
    if ($script:resimIsi -and -not $script:resimIsi.Islem.HasExited) { $script:resimIsi.Islem.Kill() }
})

Veri-Oku
$secili = @{ 'en-iyi' = $ui.BicimEnIyi; '720' = $ui.Bicim720; 'ses' = $ui.BicimSes }[[string]$script:veri.ayarlar.bicim]
if (-not $secili) { $secili = $ui.BicimEnIyi }
$secili.IsChecked = $true
[void]$pencere.ShowDialog()
