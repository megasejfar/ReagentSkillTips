<#
    Laver ikonerne til sorteringen i indstillingsvinduet (64 x 64, 32-bit TGA
    med alfakanal, samme format som Media/Round.tga). Hvide figurer, som
    addonet farver med SetVertexColor:

      Media/SortAsc.tga   pil nedad og tre streger fra kort til lang (stigende)
      Media/SortDesc.tga  pil nedad og tre streger fra lang til kort (faldende)
      Media/Chevron.tga   lille "v" til rullelisten

        powershell -NoProfile -ExecutionPolicy Bypass -File tools\build-sort-icons.ps1
#>
param([string]$OutDir = (Join-Path (Split-Path $PSScriptRoot -Parent) "Media"))

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

$size = 64

function New-Canvas {
    $bmp = New-Object System.Drawing.Bitmap($size, $size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.Clear([System.Drawing.Color]::Transparent)
    return @($bmp, $g)
}

function Save-Tga($bmp, [string]$path) {
    $ms = New-Object System.IO.MemoryStream
    $w = New-Object System.IO.BinaryWriter($ms)
    # Header: ingen id, ingen farvetabel, type 2 (ukomprimeret), 32 bit,
    # 8 alfabit, rækkerne nedefra og op (som Round.tga)
    $w.Write([byte[]](0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0))
    $w.Write([uint16]$size); $w.Write([uint16]$size)
    $w.Write([byte]32); $w.Write([byte]0x08)
    for ($y = $size - 1; $y -ge 0; $y--) {
        for ($x = 0; $x -lt $size; $x++) {
            $c = $bmp.GetPixel($x, $y)
            $w.Write([byte]255); $w.Write([byte]255); $w.Write([byte]255); $w.Write([byte]$c.A)
        }
    }
    $w.Write([byte[]](0, 0, 0, 0, 0, 0, 0, 0))
    $w.Write([System.Text.Encoding]::ASCII.GetBytes("TRUEVISION-XFILE.")); $w.Write([byte]0)
    $w.Flush()
    [IO.File]::WriteAllBytes($path, $ms.ToArray())
    "Wrote $path ($((Get-Item -LiteralPath $path).Length) bytes)"
}

function Draw-Sort([int[]]$lengths, [string]$name) {
    $bmp, $g = New-Canvas
    $white = [System.Drawing.Brushes]::White
    # Pil nedad: skaft og spids
    $g.FillRectangle($white, 11, 6, 7, 36)
    $pts = [System.Drawing.PointF[]]@(
        (New-Object System.Drawing.PointF(1, 38)),
        (New-Object System.Drawing.PointF(28, 38)),
        (New-Object System.Drawing.PointF(14.5, 58)))
    $g.FillPolygon($white, $pts)
    # Tre streger
    $ys = 10, 27, 44
    for ($i = 0; $i -lt 3; $i++) {
        $g.FillRectangle($white, 34, $ys[$i], $lengths[$i], 8)
    }
    $g.Dispose()
    Save-Tga $bmp (Join-Path $OutDir $name)
    $bmp.Dispose()
}

Draw-Sort @(10, 19, 28) "SortAsc.tga"
Draw-Sort @(28, 19, 10) "SortDesc.tga"

$bmp, $g = New-Canvas
$pen = New-Object System.Drawing.Pen([System.Drawing.Color]::White, 8)
$pen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
$pen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
$pen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
$g.DrawLines($pen, [System.Drawing.PointF[]]@(
    (New-Object System.Drawing.PointF(14, 22)),
    (New-Object System.Drawing.PointF(32, 42)),
    (New-Object System.Drawing.PointF(50, 22))))
$pen.Dispose(); $g.Dispose()
Save-Tga $bmp (Join-Path $OutDir "Chevron.tga")
$bmp.Dispose()
