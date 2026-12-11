@echo off
chcp 65001 >nul
title Compilar MSGAS Servico de Campo (Flutter Release APK)
echo ============================================================================
echo   MSGAS SERVICO DE CAMPO - COMPILADOR FLUTTER (RELEASE APK)
echo ============================================================================
echo.

cd /d "%~dp0"
if exist "C:\Program Files\Microsoft\jdk-17.0.21.103-hotspot\bin\java.exe" (
    set "JAVA_HOME=C:\Program Files\Microsoft\jdk-17.0.21.103-hotspot"
) else if exist "C:\Program Files\Microsoft\jdk-17.0.21.102-hotspot\bin\java.exe" (
    set "JAVA_HOME=C:\Program Files\Microsoft\jdk-17.0.21.102-hotspot"
) else (
    for /d %%D in ("C:\Program Files\Microsoft\jdk-17*") do set "JAVA_HOME=%%D"
)
set "PATH=%JAVA_HOME%\bin;%PATH%"
set "ANDROID_HOME=C:\Automacao\Ferramentas\android-sdk"
set "ANDROID_SDK_ROOT=C:\Automacao\Ferramentas\android-sdk"
set "GRADLE_OPTS=-Djava.net.preferIPv4Stack=true"
set "JAVA_TOOL_OPTIONS=-Djava.net.preferIPv4Stack=true"
set "FLUTTER_BIN=C:\Automacao\Ferramentas\flutter\bin\flutter.bat"

if not exist "%FLUTTER_BIN%" (
    echo [ERRO] Flutter SDK nao encontrado em "%FLUTTER_BIN%".
    if /I not "%~1"=="--nopause" pause
    exit /b 1
)

echo [0/3] Verificando trava Forward-Fix G7 (versionCode crescente)...
powershell -NoProfile -ExecutionPolicy Bypass -Command "$m=[regex]::Match((Get-Content -Raw 'pubspec.yaml'),'(?m)^version:\s*([^\s+]+)\+(\d+)'); if(-not $m.Success){Write-Error 'version invalida em pubspec.yaml'; exit 1}; $vc=[int]$m.Groups[2].Value; $uf='releases\ultimo_version_code.txt'; $ult=0; if(Test-Path $uf){$ult=[int]((Get-Content -Raw $uf).Trim())}; if($vc -le $ult){Write-Host ('[BLOQUEADO G7] versionCode atual ('+$vc+') deve ser MAIOR que ultimo publicado ('+$ult+').') -ForegroundColor Red; exit 1}; Write-Host ('[OK G7] version='+$m.Groups[1].Value+'+'+$vc+' (anterior='+$ult+')')"
if errorlevel 1 (
    echo.
    echo [ERRO] Compilacao cancelada pela trava Forward-Fix G7.
    if /I not "%~1"=="--nopause" pause
    exit /b 1
)

if exist "android\gradlew.bat" (
    call "android\gradlew.bat" -p android --stop >nul 2>&1
)
if exist "build" (
    attrib -R "build\*" /S /D >nul 2>&1
)
if exist "build\app\intermediates\merged_native_libs" (
    rmdir /s /q "build\app\intermediates\merged_native_libs" >nul 2>&1
)
if exist "build\app\intermediates\incremental\release\mergeReleaseResources" (
    rmdir /s /q "build\app\intermediates\incremental\release\mergeReleaseResources" >nul 2>&1
)

echo [1/3] Validando arquitetura, seguranca e testes (Executar-Validar-Projeto.bat)...
call "%~dp0Executar-Validar-Projeto.bat"
if errorlevel 1 (
    echo.
    echo [ERRO] Compilacao cancelada pelo Gate de Arquitetura e Seguranca.
    if /I not "%~1"=="--nopause" pause
    exit /b 1
)

if not exist "%~dp0build\tmp_gradle" mkdir "%~dp0build\tmp_gradle"
set "TEMP=%~dp0build\tmp_gradle"
set "TMP=%~dp0build\tmp_gradle"

echo [2/3] Compilando APK de Release ofuscado (flutter build apk --release --no-pub --obfuscate)...
call "%FLUTTER_BIN%" build apk --release --no-pub --obfuscate --split-debug-info=build\symbols
if errorlevel 1 (
    echo.
    echo [ERRO] Falha durante a compilacao do APK.
    if /I not "%~1"=="--nopause" pause
    exit /b 1
)

if not exist "dist" mkdir "dist"
copy /Y "build\app\outputs\flutter-apk\app-release.apk" "dist\MSGAS_Servico_de_Campo.apk" >nul

echo [3/3] Arquivando pacote Release em releases\ (APK + mapping + SHA-256)...
powershell -NoProfile -ExecutionPolicy Bypass -Command "$m=[regex]::Match((Get-Content -Raw 'pubspec.yaml'),'(?m)^version:\s*([^\s+]+)\+(\d+)'); $ver=$m.Groups[1].Value; $vc=[int]$m.Groups[2].Value; $dir='releases\v'+$ver+'+'+$vc; New-Item -ItemType Directory -Force -Path $dir | Out-Null; Copy-Item -Force 'dist\MSGAS_Servico_de_Campo.apk' (Join-Path $dir 'MSGAS_Servico_de_Campo.apk'); if(Test-Path 'build\app\outputs\mapping\release\mapping.txt'){Copy-Item -Force 'build\app\outputs\mapping\release\mapping.txt' (Join-Path $dir 'mapping.txt')}; if(Test-Path 'build\symbols'){Copy-Item -Recurse -Force 'build\symbols' (Join-Path $dir 'symbols')}; $hashes=Get-ChildItem $dir -File | Where-Object {$_.Name -ne 'SHA256SUMS.txt' -and $_.Name -ne 'NOTAS.txt'} | ForEach-Object {(Get-FileHash -Algorithm SHA256 $_.FullName).Hash.ToLower()+'  '+$_.Name}; [System.IO.File]::WriteAllLines((Join-Path $dir 'SHA256SUMS.txt'), $hashes); [System.IO.File]::WriteAllText((Join-Path $dir 'NOTAS.txt'), 'Release '+$ver+'+'+$vc+' gerada em '+(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')+[Environment]::NewLine); [System.IO.File]::WriteAllText('releases\ultimo_version_code.txt', [string]$vc); Write-Host ('[OK] Arquivado em '+$dir+' (ultimo_version_code='+$vc+')')"

echo.
echo [OK] SUCESSO! APK atualizado em:
echo       %~dp0dist\MSGAS_Servico_de_Campo.apk
echo.
if /I not "%~1"=="--nopause" pause
