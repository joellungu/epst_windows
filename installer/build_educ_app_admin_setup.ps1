$ErrorActionPreference = 'Stop'

$projectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$setupScript = Join-Path $PSScriptRoot 'educ_app_admin_setup.iss'
$releasePath = Join-Path $projectRoot 'build\windows\x64\runner\Release'
$outputPath = Join-Path $projectRoot 'dist\Educ_App_Admin_Setup_1.0.0.exe'
$compilerCandidates = @(
    (Get-Command ISCC.exe -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source -ErrorAction SilentlyContinue),
    (Join-Path $env:ProgramFiles 'Inno Setup 7\ISCC.exe'),
    (Join-Path $env:ProgramFiles 'Inno Setup 6\ISCC.exe'),
    (Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 7\ISCC.exe'),
    (Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6\ISCC.exe')
) | Where-Object { $_ -and (Test-Path -LiteralPath $_ -PathType Leaf) }

if (-not (Test-Path -LiteralPath $setupScript -PathType Leaf)) {
    throw "Script Inno Setup introuvable : $setupScript"
}
foreach ($requiredFile in @(
    (Join-Path $releasePath 'educ_app_admin.exe'),
    (Join-Path $releasePath 'flutter_windows.dll'),
    (Join-Path $releasePath 'data\app.so'),
    (Join-Path $projectRoot 'windows\runner\resources\app_icon.ico')
)) {
    if (-not (Test-Path -LiteralPath $requiredFile -PathType Leaf)) {
        throw "Fichier de compilation introuvable : $requiredFile"
    }
}
if (-not $compilerCandidates) {
    throw 'Inno Setup Compiler (ISCC.exe) est introuvable. Installe Inno Setup puis relance ce script.'
}

$compilerPath = $compilerCandidates | Select-Object -First 1
& $compilerPath $setupScript
if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $outputPath -PathType Leaf)) {
    throw "La compilation Inno Setup a échoué avec : $compilerPath"
}

Get-Item -LiteralPath $outputPath | Select-Object FullName, Length, LastWriteTime
