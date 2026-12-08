# Crea la firma definitiva de Connect Do (una sola vez en la vida de la app).
# Ejecutar en PowerShell, desde la carpeta Connect_Do:
#   powershell -ExecutionPolicy Bypass -File tool\crear-firma.ps1
#
# La clave se escribe aqui, no se muestra y no sale de esta computadora.
# (Sin tildes: PowerShell 5 las mostraria mal.)

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$folder = Join-Path $env:USERPROFILE 'Connect Do - firma'
$store = Join-Path $folder 'connect_do.jks'
$props = Join-Path $root 'android\key.properties'
$keytool = 'C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe'
$alias = 'connectdo'

if (-not (Test-Path $keytool)) { throw "No se encontro keytool en $keytool" }
if ((Test-Path $store) -or (Test-Path $props)) {
    throw 'La firma ya existe. No la vuelvas a crear: nadie podria actualizar la app.'
}

function Read-Plain([string]$label) {
    $secure = Read-Host $label -AsSecureString
    return (New-Object Net.NetworkCredential('', $secure)).Password
}

Write-Host ''
Write-Host 'Elige una clave de 8 o mas letras y numeros (sin espacios ni simbolos).'
Write-Host 'Guardala bien: si se pierde, nadie podra actualizar la app.'
Write-Host ''
$password = Read-Plain 'Clave'
if ($password -cnotmatch '^[A-Za-z0-9]{8,}$') {
    throw 'La clave debe tener 8 o mas letras sin tilde o numeros. Intentalo de nuevo.'
}
if ($password -cne (Read-Plain 'Repite la clave')) {
    throw 'Las claves no coinciden. Intentalo de nuevo.'
}

New-Item -ItemType Directory -Force $folder | Out-Null

# La clave va por una variable de entorno, no en el comando.
$env:CONNECT_DO_PASS = $password
try {
    & $keytool -genkeypair -keystore $store -storetype PKCS12 -alias $alias `
        -keyalg RSA -keysize 2048 -validity 10950 `
        -dname 'CN=Connect Do, O=Blue Forest, C=SV' `
        -storepass:env CONNECT_DO_PASS -keypass:env CONNECT_DO_PASS
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $store)) { throw 'No se pudo crear la firma.' }

    $details = & $keytool -list -v -keystore $store -alias $alias -storepass:env CONNECT_DO_PASS
    if ($LASTEXITCODE -ne 0) { throw 'No se pudo leer la firma.' }
} finally {
    Remove-Item Env:CONNECT_DO_PASS -ErrorAction SilentlyContinue
}

$content = @(
    "storePassword=$password",
    "keyPassword=$password",
    "keyAlias=$alias",
    "storeFile=$($store.Replace('\', '/'))"
) -join "`n"
[IO.File]::WriteAllText($props, $content + "`n", (New-Object Text.UTF8Encoding $false))

# Las huellas son publicas: van dentro de cada APK.
$text = $details -join "`n"
$sha1 = [regex]::Match($text, 'SHA1:\s*([0-9A-F:]+)').Groups[1].Value
$sha256 = [regex]::Match($text, 'SHA256:\s*([0-9A-F:]+)').Groups[1].Value
if (-not $sha1 -or -not $sha256) { throw 'No se pudieron leer las huellas.' }
$prints = "SHA-1   $sha1`nSHA-256 $sha256`n"
[IO.File]::WriteAllText((Join-Path $root 'android\firma.txt'), $prints)

Write-Host ''
Write-Host 'LISTO. Firma creada.' -ForegroundColor Green
Write-Host ''
Write-Host $prints
Write-Host 'Ahora haz DOS copias de seguridad (USB y nube privada) de esta carpeta:'
Write-Host "  $folder" -ForegroundColor Yellow
Write-Host 'Y guarda la clave en un lugar aparte.'
