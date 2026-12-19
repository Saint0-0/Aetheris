# Generates Aetheris theme wallpapers in the layered-wave style of Obsidian.jpg:
# smooth diagonal bands, soft colour blooms, lit rims and a little grain.
#
#   powershell -ExecutionPolicy Bypass -File assets/wallpapers/generate_wallpapers.ps1
#
# By default it writes the ten Round 78 dark themes at 3840x2160 JPEG quality 92
# next to this script, without touching the existing forty JPGs. Use -Themes to
# pick specific names or -OutDir to write somewhere else, e.g. a test folder:
#
#   powershell -ExecutionPolicy Bypass -File assets/wallpapers/generate_wallpapers.ps1 `
#       -Themes Obsidian -OutDir "$env:TEMP\wallpapers"
#
# Palette layout: bg top-right, bg bottom, highlight, band light -> deep (x5),
# secondary glow. Add a theme by appending a Colors entry and (optionally) the
# default -Themes list. Upload the JPGs to Roblox and put the ids in
# THEME_WALLPAPERS (src/Themes/ThemeDefinitions.luau); until then the library
# falls back to the Base wallpaper or a local Aetheris/Wallpapers/<Name>.jpg.

param(
	[string[]]$Themes = @(
		"Loden",
		"Cobalt",
		"Mirage",
		"Juniper",
		"Harbor",
		"Lichen",
		"Zinc",
		"Iron",
		"Nickel",
		"Ink"
	),
	[int]$Width = 3840,
	[int]$Height = 2160,
	[int]$Quality = 92,
	[string]$OutDir = $PSScriptRoot
)

Add-Type -AssemblyName System.Drawing

$palettes = @{
	Obsidian = @{ Seed = 5; Colors = @("#5C1BFF", "#260978", "#E45CE6", "#9838E6", "#7029DC", "#5217C4", "#360F96", "#1B074F", "#7A5CFF") }
	Loden = @{ Seed = 11; Colors = @("#6FA8A3", "#2E3A33", "#EFE0B0", "#C9C08E", "#96A078", "#6E8264", "#4C6355", "#2A3A35", "#8CD0D3") }
	Cobalt = @{ Seed = 17; Colors = @("#3E63E8", "#14162E", "#FFB070", "#7AA2F7", "#5A6FE0", "#7D5FE6", "#3B3E9E", "#15173A", "#7DCFFF") }
	Mirage = @{ Seed = 23; Colors = @("#6247E0", "#1B102C", "#FF7EDB", "#F45CC9", "#B084EB", "#7C50DB", "#4C2D9E", "#241341", "#36F9F6") }
	Juniper = @{ Seed = 29; Colors = @("#1E9A87", "#0C241E", "#E8C84A", "#8CD3CB", "#3FC7AC", "#2A927B", "#1D5E50", "#102C26", "#D2689C") }
	Harbor = @{ Seed = 31; Colors = @("#3F78E8", "#1D2A33", "#89DDFF", "#82AAFF", "#6387E8", "#4C6FB8", "#334E86", "#1B2938", "#F07178") }
	Lichen = @{ Seed = 37; Colors = @("#5F9B79", "#1E2A25", "#D699B6", "#A7C080", "#7FA36C", "#5C8059", "#3D5A45", "#22322B", "#E69875") }
	Zinc = @{ Seed = 41; Colors = @("#7E99B0", "#181D23", "#E2ECF5", "#C9D6E2", "#93A5B6", "#657785", "#414F5B", "#232B33", "#6FC3E8") }
	Iron = @{ Seed = 43; Colors = @("#8C7668", "#1C1917", "#F0D8C0", "#D8C2AC", "#9E8A7B", "#6C6058", "#463F3B", "#262321", "#D98C5A") }
	Nickel = @{ Seed = 47; Colors = @("#9A98B0", "#1F1E24", "#F4F1F8", "#D9D6E2", "#A7A4B4", "#777586", "#4D4B59", "#29282F", "#C8B2E0") }
	Ink = @{ Seed = 53; Colors = @("#36539E", "#080B12", "#D6E4FF", "#6F86B8", "#4A6198", "#324573", "#1F2C4A", "#0D1220", "#C6A176") }
}

$source = @"
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;

public static class WallpaperArt
{
    private static double Clamp01(double v)
    {
        return v < 0.0 ? 0.0 : (v > 1.0 ? 1.0 : v);
    }

    private static double Smooth(double e0, double e1, double x)
    {
        double t = Clamp01((x - e0) / (e1 - e0));
        return t * t * (3.0 - 2.0 * t);
    }

    private static double[] ParseHex(string hex)
    {
        string s = hex.Trim();
        if (s.StartsWith("#")) { s = s.Substring(1); }
        if (s.Length != 6)
        {
            throw new ArgumentException("Expected a #RRGGBB palette colour, got: " + hex);
        }
        return new double[3] {
            (double)Convert.ToInt32(s.Substring(0, 2), 16),
            (double)Convert.ToInt32(s.Substring(2, 2), 16),
            (double)Convert.ToInt32(s.Substring(4, 2), 16)
        };
    }

    private static double[] Mix(double[] a, double[] b, double t)
    {
        return new double[3] {
            a[0] + (b[0] - a[0]) * t,
            a[1] + (b[1] - a[1]) * t,
            a[2] + (b[2] - a[2]) * t
        };
    }

    private static void AddBloom(double[] col, double[] glow, double nx, double ny, double cx, double cy, double radius, double strength)
    {
        double dx = nx - cx;
        double dy = ny - cy;
        double f = Math.Exp(-(dx * dx + dy * dy) / (radius * radius));
        double amount = Math.Min(1.0, strength * f);
        for (int i = 0; i < 3; i++)
        {
            col[i] += (glow[i] - col[i]) * amount;
        }
    }

    private static double[] BandColor(int k, double v, double along, double[] bg, double[][] layers, double[] highlight, double[] bgBottom, double[] bounds)
    {
        if (k <= 0)
        {
            return new double[3] { bg[0], bg[1], bg[2] };
        }
        double[] baseCol = layers[k - 1];
        double up = Math.Pow(1.0 - along, 1.5);
        double down = Math.Pow(along, 1.4);
        double[] col = new double[3];
        for (int i = 0; i < 3; i++)
        {
            double x = baseCol[i];
            x += (highlight[i] - x) * (0.24 * up);
            x += (bgBottom[i] - x) * (0.5 * down);
            col[i] = x;
        }
        double depth = v - bounds[k - 1];
        if (depth < 0.0) { depth = 0.0; }
        double shadow = Math.Exp(-depth / 0.055);
        double rim = Math.Exp(-depth / 0.0075);
        double rimStrength = 0.26 * (1.0 - 0.55 * along);
        double[] rimColor = new double[3] {
            highlight[0] + (255.0 - highlight[0]) * 0.22,
            highlight[1] + (255.0 - highlight[1]) * 0.22,
            highlight[2] + (255.0 - highlight[2]) * 0.22
        };
        for (int i = 0; i < 3; i++)
        {
            double x = col[i] * (1.0 - 0.15 * shadow);
            x += (rimColor[i] - x) * (rimStrength * rim);
            col[i] = x;
        }
        return col;
    }

    private static ImageCodecInfo JpegCodec()
    {
        ImageCodecInfo[] codecs = ImageCodecInfo.GetImageEncoders();
        foreach (ImageCodecInfo codec in codecs)
        {
            if (codec.MimeType == "image/jpeg") { return codec; }
        }
        return null;
    }

    public static void Generate(string path, int width, int height, int quality, int seed, string[] hex)
    {
        if (hex.Length != 9)
        {
            throw new ArgumentException("Wallpaper palette needs 9 colours.");
        }
        double[][] pal = new double[9][];
        for (int i = 0; i < 9; i++) { pal[i] = ParseHex(hex[i]); }
        double[] bgTop = pal[0];
        double[] bgBottom = pal[1];
        double[] highlight = pal[2];
        double[][] layers = new double[5][] { pal[3], pal[4], pal[5], pal[6], pal[7] };
        double[] glow = pal[8];

        double[] baseV = new double[5] { -0.42, -0.17, 0.08, 0.33, 0.58 };
        double[] phase = new double[5];
        Random phaseRng = new Random(seed * 7919 + 17);
        for (int i = 0; i < 5; i++) { phase[i] = phaseRng.NextDouble() * Math.PI * 2.0; }

        using (Bitmap bmp = new Bitmap(width, height, PixelFormat.Format32bppArgb))
        {
            BitmapData data = bmp.LockBits(new Rectangle(0, 0, width, height), ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
            int[] px = new int[width * height];
            Random grain = new Random(seed * 104729 + 3);
            double aa = 1.6 / height * 1.7;
            double[] bounds = new double[5];

            for (int y = 0; y < height; y++)
            {
                double ny = (double)y / (height - 1);
                int row = y * width;
                for (int x = 0; x < width; x++)
                {
                    double nx = (double)x / (width - 1);
                    double u = nx * 0.78 + ny * 0.62;
                    double v = -nx * 0.62 + ny * 0.78;
                    double along = Clamp01(u / 1.406);

                    for (int i = 0; i < 5; i++)
                    {
                        double p = phase[i];
                        bounds[i] = baseV[i]
                            + 0.085 * Math.Sin(u * 4.35 + p)
                            + 0.034 * Math.Sin(u * 8.9 + p * 1.7 + 1.1)
                            + 0.022 * Math.Sin(u * 2.15 + p * 0.6 + 0.4);
                    }

                    double bgMix = Clamp01(0.5 + (nx * 0.72 - ny * 0.62) * 1.05);
                    double[] bg = Mix(bgBottom, bgTop, bgMix);
                    AddBloom(bg, highlight, nx, ny, 0.26, 0.02, 0.40, 0.62);
                    AddBloom(bg, glow, nx, ny, 0.96, 0.10, 0.52, 0.5);
                    AddBloom(bg, bgBottom, nx, ny, 0.02, 1.0, 0.55, 0.55);
                    AddBloom(bg, glow, nx, ny, 0.60, 0.84, 0.42, 0.16);

                    int k = 0;
                    while (k < 5 && v > bounds[k]) { k++; }
                    double[] col = BandColor(k, v, along, bg, layers, highlight, bgBottom, bounds);

                    if (k >= 1)
                    {
                        double dPrev = v - bounds[k - 1];
                        if (dPrev < aa)
                        {
                            double[] prev = BandColor(k - 1, v, along, bg, layers, highlight, bgBottom, bounds);
                            col = Mix(prev, col, Smooth(-aa, aa, dPrev));
                        }
                    }
                    if (k < 5)
                    {
                        double dNext = v - bounds[k];
                        if (dNext > -aa)
                        {
                            double[] next = BandColor(k + 1, v, along, bg, layers, highlight, bgBottom, bounds);
                            col = Mix(col, next, Smooth(-aa, aa, dNext));
                        }
                    }

                    double vx = (nx - 0.5) * 2.0;
                    double vy = (ny - 0.5) * 2.0;
                    double vig = 1.0 - 0.14 * Math.Pow(Math.Min(1.0, Math.Sqrt(vx * vx * 0.6 + vy * vy * 0.6)), 2.2);
                    double n = (grain.NextDouble() + grain.NextDouble() + grain.NextDouble() - 1.5) * 1.6;

                    int r = (int)Math.Round(col[0] * vig + n);
                    int g = (int)Math.Round(col[1] * vig + n);
                    int b = (int)Math.Round(col[2] * vig + n);
                    if (r < 0) { r = 0; } else if (r > 255) { r = 255; }
                    if (g < 0) { g = 0; } else if (g > 255) { g = 255; }
                    if (b < 0) { b = 0; } else if (b > 255) { b = 255; }
                    px[row + x] = (255 << 24) | (r << 16) | (g << 8) | b;
                }
            }

            Marshal.Copy(px, 0, data.Scan0, px.Length);
            bmp.UnlockBits(data);
            SaveJpeg(bmp, path, quality);
        }
    }

    private static void SaveJpeg(Bitmap bmp, string path, int quality)
    {
        ImageCodecInfo codec = JpegCodec();
        if (codec == null)
        {
            bmp.Save(path, ImageFormat.Jpeg);
            return;
        }
        EncoderParameters parameters = new EncoderParameters(1);
        parameters.Param[0] = new EncoderParameter(System.Drawing.Imaging.Encoder.Quality, (long)quality);
        bmp.Save(path, codec, parameters);
    }
}
"@

Add-Type -TypeDefinition $source -ReferencedAssemblies System.Drawing

if (-not (Test-Path -LiteralPath $OutDir)) {
	New-Item -ItemType Directory -Path $OutDir -Force | Out-Null
}

foreach ($name in $Themes) {
	if (-not $palettes.ContainsKey($name)) {
		throw "Unknown wallpaper palette '$name'. Known: $((($palettes.Keys | Sort-Object) -join ', '))"
	}
	$entry = $palettes[$name]
	$outPath = Join-Path $OutDir "$name.jpg"
	$sw = [System.Diagnostics.Stopwatch]::StartNew()
	[WallpaperArt]::Generate($outPath, $Width, $Height, $Quality, $entry.Seed, $entry.Colors)
	$sw.Stop()
	$size = (Get-Item -LiteralPath $outPath).Length
	Write-Output ("wrote {0} ({1}x{2}, {3:N0} bytes, {4:N1}s)" -f $outPath, $Width, $Height, $size, $sw.Elapsed.TotalSeconds)
}
