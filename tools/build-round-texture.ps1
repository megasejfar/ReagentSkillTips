<#
    Laver Media/Round.tga: en hvid cirkel med bløde kanter (64 x 64, 32-bit TGA
    med alfakanal, samme format som Media/MinimapIcon.tga). Indstillingsvinduet
    bygger alle runde hjørner, kontakter og knopper ud fra den og farver den
    med SetVertexColor.

        powershell -NoProfile -ExecutionPolicy Bypass -File tools\build-round-texture.ps1
#>
param([string]$Out = (Join-Path (Split-Path $PSScriptRoot -Parent) "Media\Round.tga"))

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

$size = 64
$bmp = New-Object System.Drawing.Bitmap($size, $size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
$g.Clear([System.Drawing.Color]::Transparent)
$g.FillEllipse([System.Drawing.Brushes]::White, 0, 0, $size, $size)
$g.Dispose()

$ms = New-Object System.IO.MemoryStream
$w = New-Object System.IO.BinaryWriter($ms)
# Header: ingen id, ingen farvetabel, type 2 (ukomprimeret), 32 bit, 8 alfabit,
# rækkerne nedefra og op (som MinimapIcon.tga)
$w.Write([byte[]](0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0))
$w.Write([uint16]$size); $w.Write([uint16]$size)
$w.Write([byte]32); $w.Write([byte]0x08)
for ($y = $size - 1; $y -ge 0; $y--) {
    for ($x = 0; $x -lt $size; $x++) {
        $c = $bmp.GetPixel($x, $y)
        # Hvid farve overalt, kun alfa varierer (giver rene kanter, når den farves)
        $w.Write([byte]255); $w.Write([byte]255); $w.Write([byte]255); $w.Write([byte]$c.A)
    }
}
# TGA 2.0-fod (som MinimapIcon.tga)
$w.Write([byte[]](0, 0, 0, 0, 0, 0, 0, 0))
$w.Write([System.Text.Encoding]::ASCII.GetBytes("TRUEVISION-XFILE.")); $w.Write([byte]0)
$w.Flush()
[IO.File]::WriteAllBytes($Out, $ms.ToArray())
$bmp.Dispose()
"Wrote $Out ($((Get-Item -LiteralPath $Out).Length) bytes)"
