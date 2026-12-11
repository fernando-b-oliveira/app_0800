@echo off
chcp 65001 >nul
title Validar Projeto MSGAS (Diretriz de Arquitetura e Seguranca)
echo ============================================================================
echo   MSGAS SERVICO DE CAMPO - VALIDADOR DE ARQUITETURA E SEGURANCA (GATE)
echo ============================================================================
echo.

cd /d "%~dp0"
set "FLUTTER_BIN=C:\Automacao\Ferramentas\flutter\bin\flutter.bat"

if not exist "%FLUTTER_BIN%" (
    echo [ERRO] Flutter SDK nao encontrado em "%FLUTTER_BIN%".
    exit /b 1
)

if exist "build\unit_test_assets" (
    attrib -R "build\*" /S /D >nul 2>&1
    rmdir /s /q "build\unit_test_assets" >nul 2>&1
)

echo [1/2] Analise estatica estrita (flutter analyze --no-pub lib test)...
call "%FLUTTER_BIN%" analyze --no-pub lib test
if errorlevel 1 (
    echo.
    echo [BLOQUEADO] Analise estatica encontrou alertas. Corrija antes de compilar.
    exit /b 1
)

echo.
echo [2/2] Suite de testes e Guardrails SEC/ARQ (flutter test --no-pub)...
call "%FLUTTER_BIN%" test --no-pub --reporter expanded
if errorlevel 1 (
    echo.
    echo [BLOQUEADO] Falha em testes ou guardrails de arquitetura/seguranca.
    exit /b 1
)

echo.
echo [OK] Projeto validado 100%% conforme docs\ARQUITETURA_E_SEGURANCA.md!
exit /b 0
