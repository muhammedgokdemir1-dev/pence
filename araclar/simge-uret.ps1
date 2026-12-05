# Pençe simgesini üretir: turuncu-pembe zemin üstünde aşağı inen üç pençe izi.
# Çıktı: pence.ico (kısayol için, çok boyutlu) ve pence.png (pencere ve README için).
Add-Type -AssemblyName PresentationCore, WindowsBase

function Bicak($tx, $ty, $bx, $by, $kavis, $kalinlik) {
    # Uçları sivri, ortası kalın, hafif kavisli bir pençe izi.
    $mx = ($tx + $bx) / 2; $my = ($ty + $by) / 2
    $dx = $bx - $tx; $dy = $by - $ty
    $u = [Math]::Sqrt($dx * $dx + $dy * $dy)
    $nx = -$dy / $u; $ny = $dx / $u
    $d1 = $kavis + $kalinlik; $d2 = $kavis - $kalinlik
    $p = { param($v) [Math]::Round($v, 2) }
    "M $(& $p $tx),$(& $p $ty) Q $(& $p ($mx + $nx * $d1)),$(& $p ($my + $ny * $d1)) $(& $p $bx),$(& $p $by) " +
    "Q $(& $p ($mx + $nx * $d2)),$(& $p ($my + $ny * $d2)) $(& $p $tx),$(& $p $ty) Z"
}

function Simge-Ciz([int]$boyut) {
    $kucuk = $boyut -le 32
    $kal = if ($boyut -le 20) { 27 } elseif ($kucuk) { 22 } else { 13 }
    $kav = if ($kucuk) { 8 } else { 17 }

    $g = New-Object Windows.Media.DrawingVisual
    $c = $g.RenderOpen()
    $c.PushTransform((New-Object Windows.Media.ScaleTransform(($boyut / 256), ($boyut / 256))))

    $zemin = New-Object Windows.Media.LinearGradientBrush(
        [Windows.Media.Color]::FromRgb(255, 146, 60), [Windows.Media.Color]::FromRgb(255, 40, 100),
        (New-Object Windows.Point(0, 0)), (New-Object Windows.Point(1, 1)))
    $kenar = if ($kucuk) { 0 } else { 8 }
    $c.DrawRoundedRectangle($zemin, $null, (New-Object Windows.Rect($kenar, $kenar, (256 - 2 * $kenar), (256 - 2 * $kenar))), 58, 58)

    # Üstten hafif parlaklık
    $isik = New-Object Windows.Media.LinearGradientBrush(
        [Windows.Media.Color]::FromArgb(60, 255, 255, 255), [Windows.Media.Color]::FromArgb(0, 255, 255, 255), 90)
    $c.DrawRoundedRectangle($isik, $null, (New-Object Windows.Rect($kenar, $kenar, (256 - 2 * $kenar), 120)), 58, 58)

    $golge = New-Object Windows.Media.SolidColorBrush([Windows.Media.Color]::FromArgb(70, 120, 0, 30))
    $izler = @(
        (Bicak 108 50  54 196 $kav $kal),
        (Bicak 157 36  101 218 $kav ($kal + 1)),
        (Bicak 205 56  151 200 $kav $kal)
    )
    foreach ($iz in $izler) {
        $geo = [Windows.Media.Geometry]::Parse($iz)
        if (-not $kucuk) {
            $c.PushTransform((New-Object Windows.Media.TranslateTransform(3, 5)))
            $c.DrawGeometry($golge, $null, $geo)
            $c.Pop()
        }
        $c.DrawGeometry([Windows.Media.Brushes]::White, $null, $geo)
    }
    $c.Pop()
    $c.Close()

    $r = New-Object Windows.Media.Imaging.RenderTargetBitmap($boyut, $boyut, 96, 96, [Windows.Media.PixelFormats]::Pbgra32)
    $r.Render($g)
    $r
}

function Png-Bayt($resim) {
    $e = New-Object Windows.Media.Imaging.PngBitmapEncoder
    $e.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($resim))
    $m = New-Object IO.MemoryStream
    $e.Save($m)
    , $m.ToArray()
}

function Bmp-Bayt($resim) {
    # Klasik ICO girdisi: 32 bit BGRA, alttan üste satırlar, ardından boş AND maskesi.
    $b = $resim.PixelWidth
    $duz = New-Object Windows.Media.Imaging.FormatConvertedBitmap($resim, [Windows.Media.PixelFormats]::Bgra32, $null, 0)
    $piksel = New-Object byte[] ($b * $b * 4)
    $duz.CopyPixels($piksel, $b * 4, 0)
    $maskeSatir = [int]([Math]::Ceiling($b / 32.0) * 4)
    $m = New-Object IO.MemoryStream
    $y = New-Object IO.BinaryWriter($m)
    $y.Write([UInt32]40); $y.Write([Int32]$b); $y.Write([Int32]($b * 2)); $y.Write([UInt16]1); $y.Write([UInt16]32)
    $y.Write([UInt32]0); $y.Write([UInt32]($b * $b * 4 + $maskeSatir * $b)); $y.Write([Int32]0); $y.Write([Int32]0); $y.Write([UInt32]0); $y.Write([UInt32]0)
    for ($satir = $b - 1; $satir -ge 0; $satir--) { $y.Write($piksel, $satir * $b * 4, $b * 4) }
    $y.Write((New-Object byte[] ($maskeSatir * $b)))
    $y.Flush()
    , $m.ToArray()
}

$boyutlar = 16, 20, 24, 32, 40, 48, 64, 96, 128, 256
$resimler = foreach ($b in $boyutlar) {
    $r = Simge-Ciz $b
    if ($b -eq 256) { , (Png-Bayt $r) } else { , (Bmp-Bayt $r) }
}

$cikis = Join-Path $PSScriptRoot '..\uygulama'
[IO.File]::WriteAllBytes((Join-Path $cikis 'pence.png'), $resimler[-1])

# ICO: başlık + dizin + PNG verileri
$akis = [IO.File]::Create((Join-Path $cikis 'pence.ico'))
$y = New-Object IO.BinaryWriter($akis)
$y.Write([UInt16]0); $y.Write([UInt16]1); $y.Write([UInt16]$boyutlar.Count)
$konum = 6 + 16 * $boyutlar.Count
for ($i = 0; $i -lt $boyutlar.Count; $i++) {
    $b = $boyutlar[$i]; $veri = $resimler[$i]
    $y.Write([byte]($b % 256)); $y.Write([byte]($b % 256)); $y.Write([byte]0); $y.Write([byte]0)
    $y.Write([UInt16]1); $y.Write([UInt16]32)
    $y.Write([UInt32]$veri.Length); $y.Write([UInt32]$konum)
    $konum += $veri.Length
}
foreach ($veri in $resimler) { $y.Write([byte[]]$veri) }
$y.Close()
