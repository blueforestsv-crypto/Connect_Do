# Compila Connect Do y publica la version en GitHub Releases. Los telefonos
# la ofrecen solos (lib/services/update_service.dart).
#
#   1. Subir "version" en pubspec.yaml (ej. 0.2.0+2 -> 0.2.1+3).
#   2. Escribir las novedades en tool\novedades.txt, una por linea.
#   3. powershell -ExecutionPolicy Bypass -File tool\publicar.ps1
#
# -Probar       compila y revisa todo, pero no publica.
# -MinBuild N   obliga a actualizar a quien tenga un build menor que N.
# (Sin tildes: PowerShell 5 las mostraria mal.)

param([switch]$Probar, [int]$MinBuild = 0)

$ErrorActionPreference = 'Stop'
$repo = 'blueforestsv-crypto/connect-do-app'
$root = Split-Path $PSScriptRoot -Parent
Set-Location $root

# ---------- revisar antes de compilar ----------
if (-not (Test-Path 'android\key.properties') -or -not (Test-Path 'android\firma.txt')) {
    throw 'Falta la firma. Ejecuta primero tool\crear-firma.ps1'
}
$pubspec = [IO.File]::ReadAllText("$root\pubspec.yaml")
$match = [regex]::Match($pubspec, '(?m)^version:\s*(\d+\.\d+\.\d+)\+(\d+)\s*$')
if (-not $match.Success) { throw 'No se entiende "version" en pubspec.yaml' }
$version = $match.Groups[1].Value
$build = [int]$match.Groups[2].Value
$tag = "v$version"
if ($MinBuild -gt $build) { throw 'MinBuild no puede ser mayor que el build nuevo.' }

$notes = @([IO.File]::ReadAllLines("$root\tool\novedades.txt", [Text.Encoding]::UTF8) |
    ForEach-Object { $_.Trim() } | Where-Object { $_ })
if ($notes.Count -eq 0) { throw 'Escribe las novedades en tool\novedades.txt' }

if (-not $Probar) {
    if (git status --porcelain) { throw 'Hay cambios sin commit.' }
    $tags = @(gh release list -R $repo --limit 100 --json tagName --jq '.[].tagName')
    if ($LASTEXITCODE -ne 0) { throw 'No se pudo entrar a GitHub. Ejecuta: gh auth login' }
    if ($tags -contains $tag) { throw "La version $tag ya se publico. Sube el numero en pubspec.yaml" }
    if ($tags.Count -gt 0) {
        # El build debe crecer, o Android y la app ignoran la version nueva.
        $raw = (Invoke-WebRequest -UseBasicParsing "https://github.com/$repo/releases/latest/download/version.json").Content
        if ($raw -is [byte[]]) { $raw = [Text.Encoding]::UTF8.GetString($raw) }
        $last = ConvertFrom-Json $raw
        if ($build -le $last.build) { throw "El build debe ser mayor que $($last.build)" }
    }
}

# ---------- compilar ----------
flutter build apk --release --target-platform android-arm,android-arm64
if ($LASTEXITCODE -ne 0) { throw 'La compilacion fallo.' }
$out = "$root\build\release"
New-Item -ItemType Directory -Force $out | Out-Null
$apk = "$out\connect-do.apk"
Copy-Item "$root\build\app\outputs\flutter-apk\app-release.apk" $apk -Force

# ---------- la firma debe ser la definitiva ----------
$env:JAVA_HOME = 'C:\Program Files\Android\Android Studio\jbr'
$tools = Get-ChildItem "$env:LOCALAPPDATA\Android\Sdk\build-tools" -Directory |
    Sort-Object { [version]$_.Name } | Select-Object -Last 1
$certs = (& "$($tools.FullName)\apksigner.bat" verify --print-certs $apk) -join "`n"
if ($LASTEXITCODE -ne 0) { throw 'El APK no esta bien firmado.' }
$expected = [regex]::Match([IO.File]::ReadAllText("$root\android\firma.txt"), 'SHA-256\s+([0-9A-F:]+)').Groups[1].Value
$expected = $expected.Replace(':', '').ToLower()
if ($expected.Length -ne 64 -or -not $certs.ToLower().Contains($expected)) {
    throw 'El APK no lleva la firma definitiva. No se publica: nadie podria actualizar.'
}

# ---------- datos que lee la app ----------
$info = [ordered]@{
    version   = $version
    build     = $build
    min_build = $MinBuild
    notes     = $notes
    apk       = "https://github.com/$repo/releases/download/$tag/connect-do.apk"
    sha256    = (Get-FileHash $apk -Algorithm SHA256).Hash.ToLower()
    size      = (Get-Item $apk).Length
}
$utf8 = New-Object Text.UTF8Encoding $false
[IO.File]::WriteAllText("$out\version.json", (ConvertTo-Json $info), $utf8)
[IO.File]::WriteAllText("$out\notas.md", (($notes | ForEach-Object { "- $_" }) -join "`n"), $utf8)

Write-Host "Connect Do $version (build $build), $([math]::Round($info.size / 1MB)) MB" -ForegroundColor Green
if ($Probar) { Write-Host "Prueba: no se publico. El APK esta en $apk"; exit 0 }

# ---------- publicar ----------
gh release create $tag $apk "$out\version.json" -R $repo --title "Connect Do $version" --notes-file "$out\notas.md" --latest
if ($LASTEXITCODE -ne 0) { throw 'No se pudo publicar en GitHub.' }
Write-Host "Publicada. Enlace para quien no tiene la app:" -ForegroundColor Green
Write-Host "https://github.com/$repo/releases/latest/download/connect-do.apk"
