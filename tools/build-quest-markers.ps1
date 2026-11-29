$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$artPath = Join-Path (Split-Path $PSScriptRoot -Parent) 'addon/ForeverQoL/Art'
New-Item -ItemType Directory -Path $artPath -Force | Out-Null

# Original vector artwork, rendered to power-of-two PNGs for WoW. The small
# outlined medallion treatment is inspired by Dialogue UI's reward markers;
# no Dialogue UI artwork or code is bundled or required.
foreach ($kind in @('Completed', 'Uncertain')) {
    $canvas = [Drawing.Bitmap]::new(256, 256)
    $graphics = [Drawing.Graphics]::FromImage($canvas)
    $graphics.Clear([Drawing.Color]::Transparent)
    $graphics.SmoothingMode = [Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $graphics.ScaleTransform(8, 8)
    $resources = [Collections.Generic.List[IDisposable]]::new()
    try {
        $silver = $kind -eq 'Completed'
        $rimTop = [Drawing.ColorTranslator]::FromHtml($(if ($silver) { '#e2ebec' } else { '#ffe3a0' }))
        $rimBottom = [Drawing.ColorTranslator]::FromHtml($(if ($silver) { '#5f727e' } else { '#80501d' }))
        $faceTop = [Drawing.ColorTranslator]::FromHtml($(if ($silver) { '#40515b' } else { '#684820' }))
        $faceBottom = [Drawing.ColorTranslator]::FromHtml($(if ($silver) { '#172229' } else { '#2d2114' }))
        $symbolColor = [Drawing.ColorTranslator]::FromHtml($(if ($silver) { '#edf3f3' } else { '#ffda78' }))
        $shadow = [Drawing.SolidBrush]::new([Drawing.Color]::FromArgb(160, 0, 0, 0)); $resources.Add($shadow)
        $edge = [Drawing.SolidBrush]::new([Drawing.Color]::FromArgb(255, 12, 13, 14)); $resources.Add($edge)
        $rim = [Drawing.Drawing2D.LinearGradientBrush]::new([Drawing.RectangleF]::new(3, 2, 26, 26), $rimTop, $rimBottom, [single]90); $resources.Add($rim)
        $face = [Drawing.Drawing2D.LinearGradientBrush]::new([Drawing.RectangleF]::new(5, 4, 22, 22), $faceTop, $faceBottom, [single]90); $resources.Add($face)
        $graphics.FillEllipse($shadow, 2, 3, 28, 28)
        $graphics.FillEllipse($edge, 2, 1, 28, 28)
        $graphics.FillEllipse($rim, 3, 2, 26, 26)
        $graphics.FillEllipse($edge, 4.5, 3.5, 23, 23)
        $graphics.FillEllipse($face, 5.5, 4.5, 21, 21)

        $path = [Drawing.Drawing2D.GraphicsPath]::new(); $resources.Add($path)
        if ($silver) {
            $path.AddLines([Drawing.PointF[]]@([Drawing.PointF]::new(9, 15.5), [Drawing.PointF]::new(14, 20.5), [Drawing.PointF]::new(23, 10)))
        } else {
            $path.AddBezier(11, 10.5, 11, 6, 22, 5.5, 22, 11)
            $path.AddBezier(22, 11, 22, 15, 16, 15, 16, 19)
        }
        $outline = [Drawing.Pen]::new([Drawing.Color]::FromArgb(220, 12, 14, 15), [single]4.5); $resources.Add($outline)
        $symbol = [Drawing.Pen]::new($symbolColor, [single]3.1); $resources.Add($symbol)
        foreach ($pen in @($outline, $symbol)) {
            $pen.StartCap = $pen.EndCap = [Drawing.Drawing2D.LineCap]::Round
            $pen.LineJoin = [Drawing.Drawing2D.LineJoin]::Round
            $graphics.DrawPath($pen, $path)
        }
        if (-not $silver) {
            $dot = [Drawing.SolidBrush]::new($symbolColor); $resources.Add($dot)
            $graphics.FillEllipse($edge, 13.8, 21.3, 4.4, 4.4)
            $graphics.FillEllipse($dot, 14.5, 22, 3, 3)
        }
        $output = [Drawing.Bitmap]::new(64, 64)
        $scaled = [Drawing.Graphics]::FromImage($output)
        try {
            $scaled.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
            $scaled.DrawImage($canvas, 0, 0, 64, 64)
            $output.Save((Join-Path $artPath "QuestItem$kind.png"), [Drawing.Imaging.ImageFormat]::Png)
        } finally { $scaled.Dispose(); $output.Dispose() }
    } finally {
        foreach ($resource in $resources) { $resource.Dispose() }
        $graphics.Dispose(); $canvas.Dispose()
    }
}
Write-Output 'Rendered original completed/uncertain quest-item badges (64x64 RGBA).'
